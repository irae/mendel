# Mendel design

Mendel is a build pipeline and runtime framework for serving different code to different users from one codebase without accumulating technical debt. Teams use it for gated features, white-label sites, gradual feature rollouts, and large-scale A/B testing. The architecture originated at Yahoo in 2014 to support teams running concurrent experiments on large web applications.

## Principles

Mendel follows strict design principles that govern the rest of this document and its implementation.

- **Variation performance.**
    - **Zero payload overhead.** No client-side code for any inactive or alternative variation transfers to the browser.
    - **Synchronous, fast variation resolution.** Production servers perform no HTTP or filesystem I/O at request time to resolve bundle URLs or build payloads.
- **Variation maintainability.**
    - **Immediately disposable.** Removing a variation deletes a folder and its configuration entry, including bulk cleanup of many variations at once.
    - **Low maintenance overhead.** A variation needs an update only when a file it replaces changes in `base`.
    - **Mnemonic source code.** Developers commit human-readable, meaningful variation folder names to source control.
    - **Analyzable.** Standard `diff` and `git diff` tools compare variations against `base` without custom parsers or guesswork.
- **Variation security.**
    - Compiled production client bundles contain no variation names or inactive feature code.
    - Production asset URLs contain no variation names, file paths, cookies, or user identifiers.

## Additional goals

### Development environment

Development mirrors production behavior while optimizing for rapid iteration and clear inspection.

- **Interleaved per-module source maps.** Development bundles interleave each transformed module with its own inline source map and `mendel://<project>/<path>` script identity. Mendel dropped a separate `.map` URL design because a rebuild between the bundle request and the map request would pair fresh code with a stale map. Production manifests do not inline source maps into public bundles.
- **Fast incremental rebuilds.** A long-running build daemon caches transformed modules per environment. Saving a file reprocesses only what changed, regardless of how many variations exist in the repository. Both client bundles and server-side rendering reflect the edit on reload.
- **Local variation selection.** Application middleware selects active variations per request from query strings, cookies, local hostnames, or local config without requiring an external flag or experiment service.
- **Environment-wide error reporting.** When a build fails in development, the daemon stays running. Every bundle request in that environment returns an error page with a code frame, or an error comment for CSS, until the file is fixed. Serving stale CSS alongside broken JavaScript would hide failures and diverge from production, where a broken build produces no output.

### Expected differences between development and production

- In development, browser DevTools show mnemonic variation folder names so developers can distinguish `base` modules from variation overrides.
- In production, bundle URLs and compiled outputs omit variation names so users and network observers cannot enumerate gated features, white-label sites, or active experiments.

### Performance requirements

#### Production performance

Creating a variation adds zero bytes to the `base` bundle and zero bytes to unrelated variations.

Client-side requirements:

- Zero byte overhead from inactive variations.
- Zero extra network requests when a user receives one or more variations.

Server-side requirements:

- No disk or network I/O after server startup for variation resolution.
- Consistent server-side rendering per request so server HTML and client hydration execute the same variation tree.

#### Development performance

- Saving a file reprocesses only the modified entries in the daemon cache.
- Browser DevTools preserve original source paths under mnemonic variation folder names so developers can inspect which variation supplied any line of code.

### Security

A user or network observer must not be able to inspect client code or URLs to discover gated admin interfaces, paid-tier tools, unreleased rollouts, private white-label sites, or experiment hypotheses.

Keeping variation logic out of runtime conditionals ensures inactive code never enters the compiled bundle. Content-addressed hashes replace variation names in production URLs, so automated scripts cannot guess or enumerate other bundles.

## Methodology

Mendel resolves variations through filesystem folders instead of runtime conditionals.

### Conditionals versus separate built packages

Web applications serve different code to different audiences for four common reasons:

- **Gated features.** Role-based interfaces, paid-tier tools, and invite-only screens served only to authorized accounts.
- **White-label sites.** Per-customer branding, layouts, copy, themes, and custom modules layered over one shared product codebase.
- **Feature rollouts and feature toggles.** Staged releases moving from internal staff to selected accounts to percentage rollouts.
- **Experiments at scale.** Long-running A/B tests, year-long holdbacks, and large codebases running many concurrent experiments across teams.

Teams implement these differences in one of two ways. They either evaluate conditionals at runtime inside one shared bundle, or they select modules at build time into separate packages.

```
Runtime conditionals (one shared package):

                                           +------------------+
+----------+     +---------------+         |Production Package|
|          |     |               |         |                  |
| Codebase +---> | Build Process +-------> +------+    +------+
|          |     |               |         |Code A| OR |Code B|
+----------+     +---------------+         |      |    |      |
                                           +------+----+------+

Build-time selection (separate packages):

                                           +-----------+
                                           |           |
                                     +---> | Package A |
+----------+     +---------------+   |     |           |
|          |     |               |   |     +-----------+
| Codebase +---> | Build Process +---+
|          |     |               |   |     +-----------+
+----------+     +---------------+   |     |           |
                                     +---> | Package B |
                                           |           |
                                           +-----------+
```

Isomorphic applications execute shared UI code in both Node.js and the browser, so both runtimes must apply the same selection model.

### Client-side design

Downloading unused JavaScript and CSS directly hurts client performance. Shipping conditional branches forces every user to download code paths their session can never execute, plus any flag evaluation library used to branch at runtime.

Mendel separates client code at the module level during the build. Each bundle that uses `mendel-outlet-manifest` writes a manifest containing every module's pre-transformed source and dependencies across all variations that touch it. Applications split code into multiple bundles, such as `vendor`, `main`, `lazy`, and `css`, so rarely changing dependencies retain high cache hit rates across frequent deploys.

When variation A overrides files that belong only to Bundle D, users on variation A still share identical content-addressed URLs for Bundles A, B, and C. They receive a distinct bundle only for Bundle D. Variation A's Bundle D also contains the untouched `base` modules that Bundle D needs, so the browser downloads one bundle with no extra requests.

```
Variation A overrides files that only affect Bundle D

                                          +--------------------+
                                    +---> | Base Bundle A      | (shared by all users)
                                    |     +--------------------+
                                    |     +--------------------+
                                    +---> | Base Bundle B      | (shared by all users)
+----------+     +---------------+  |     +--------------------+
|          |     |               |  |     +--------------------+
| Codebase +---> | Build Process +--+---> | Base Bundle C      | (shared by all users)
|          |     |               |  |     +--------------------+
+----------+     +---------------+  |     +--------------------+
                                    +---> | Base Bundle D      | (users without Variation A)
                                    |     +--------------------+
                                    |     +--------------------+
                                    +---> | Variation A BundleD| (users with Variation A)
                                          +--------------------+
```

Production bundles are assembled on demand from the manifest and identified by content hash. Editing a file inside one variation invalidates only the bundles that include that file. Adding or removing an override can also change the URL of other bundles that contain that module.

### Server-side design

Server performance depends on CPU time, memory footprint, and avoiding blocking I/O during request handling. Mendel splits server responsibilities into two categories.

#### Isomorphic code, SSR, and server-rendered modules

Server-rendered HTML must match the client bundle that hydrates it. Mendel compiles server-side entries through `mendel-outlet-server-side-render`, which writes a server manifest alongside per-file transformed modules. At request time, `mendel-loader` in production or `mendel-exec` in development resolves `require()` calls through the active variation chain. In production, Node must recognize the extension of every relative module that SSR loads. If any of them use `.jsx`, register the extension at server startup with `require.extensions['.jsx'] = require.extensions['.js']`.

The same server bundle can resolve both React SSR entry points and other server-rendered modules such as variation-specific email templates. Every branded or gated output then uses the same folder tree.

#### Server-only code

Mendel does not overlay backend routes, API handlers, or database logic. Applications choose active variations in server middleware using their own session, hostname, billing, or assignment logic, and always enforce server-side authorization independently of UI variations.

### Variations as filesystem folders

Take an application whose shared client and SSR modules live under `src/ui/`:

```
.
├── package.json
├── .mendelrc
├── src
│   ├── server
│   │   ├── app.js
│   │   ├── index.js
│   │   └── middleware.js
│   └── ui
│       ├── controllers
│       │   ├── main.js
│       │   ├── settings.js
│       │   └── sidebar.js
│       ├── main_bundle.js
│       └── views
│           ├── admin.js
│           ├── ads.js
│           ├── header.js
│           ├── list-item.js
│           ├── list.js
│           ├── login.js
│           └── sidebar_item.js
└── tests
    ├── server
    │   └── app.test.js
    └── ui
        └── views
            ├── admin.test.js
            ├── ads.test.js
            └── list.test.js
```

To build a variation that changes only `controllers/sidebar.js` and `views/ads.js`, create a sparse folder mirroring only those paths:

```
variations
└── new_ad_format
    ├── controllers
    │   └── sidebar.js
    └── views
        └── ads.js
```

The root variation directory name is configurable under `variation-dirs` as `variations`, `experiments`, `features`, or multiple roots. Files identical to `base` are never duplicated.

#### Filesystem variation tree resolution

Mendel merges the sparse variation directory over `base` virtually without writing a merged tree to disk. Every missing path falls through to `base`:

```
src/ui/                    variations/new_ad_format/   resolved/new_ad_format/
├── controllers            ├── controllers      +-+    ├── controllers
│   ├── main.js            │   │                  |    │   ├── main.js
│   ├── settings.js        │   │                  |    │   ├── settings.js
│   └── sidebar.js -----> X│   └── sidebar.js     |    │   └── sidebar.js
├── main_bundle.js         │                      |    ├── main_bundle.js
└── views                  └── views              +--> └── views
    ├── admin.js               │                  |        ├── admin.js
    ├── ads.js -------------> X└── ads.js         |        ├── ads.js
    ├── header.js                                 |        ├── header.js
    ├── list-item.js                              |        ├── list-item.js
    ├── list.js                                   |        ├── list.js
    ├── login.js                                  |        ├── login.js
    └── sidebar_item.js                         +-+        └── sidebar_item.js
```

#### Fulfilling the maintainability goals

- **Disposable by deletion.** Delete `variations/new_ad_format/` and its `.mendelrc` entry, and the variation is gone.
- **Upfront visibility.** Unit and browser tests can target one variation before any user receives it.
- **Mnemonic source code.** Folder names describe the feature, white-label site, or experiment in plain language, such as `admin_tools`, `partner_acme`, or `logo_short`.
- **Analyzable.** Standard `diff` tools compare any variation against `base`, and counting files inside a variation folder shows its footprint at a glance.

The screenshots below come from a production variation on Yahoo Mobile Search in 2015, showing how development source maps expose variation folders alongside base files in browser DevTools:

![visualization of development tree and source maps in different browsers](design_0.png)

In DevTools quick-open, typing a mnemonic variation name lists every file that variation touches:

![source maps auto completion in chrome based on mnemonic variation name](design_1.png)

Side-by-side comparison of the `base` experience and a variation changing the logo, with source maps pointing directly to each tree:

![visual outcome of a variation and source maps tree comparison](design_2.png)

Standard `diff` compares the variation directly against `base`:

```diff
diff src/client/default/less/searchbox.less src/client/logo_short/less/searchbox.less
7,9c7,9
< @YlogoIconWidth: 0;
< @YlogoIconHeight: 0;
< @YlogoWidth: @YlogoIconWidth;
---
> @YlogoIconWidth: 36px;
> @YlogoIconHeight: 36px;
> @YlogoWidth: @YlogoIconWidth + 4px;
15a16,26
>   .logo {
>     position: absolute;
>     background-size: @YlogoIconWidth @YlogoIconHeight;
>     width: @YlogoIconWidth;
>     height: @YlogoIconHeight;
>     background-repeat: no-repeat;
>     background-image: url('../../client/img/logo.png');
>     opacity: 1;
>     z-index: 1;
>     user-select:none;
>   }
149,150c160,161
<   30%     { width:@sboxwidth; }
<   100%    { width:@sboxwidth; }
---
>   30%     { transform: translateX(0);width:@sboxwidth; }
>   100%    { transform: translateX(0);width:@sboxwidth; }
```

#### Extra benefits of the filesystem folder approach

- **Isolates complexity.** Reading a `base` component shows only the default implementation, free of nested conditionals and interleaved permutations.
- **Composable layers.** Shared layers, such as a custom-domain foundation, a dark theme, a regional notice, or a base feature, compose declaratively through fallback chains.
- **Works with standard developer tools.** Engineers can `grep` `base` without reading variation branches, or `grep` `variations/` to find every variation touching a component.
- **Covers every file type.** JavaScript, JSX, CSS, Less, JSON configuration, copy overrides, plaintext templates, and server-rendered modules all follow one uniform resolution rule. Runtime conditionals only work in JavaScript.
- **Deterministic precedence.** Inline conditionals can evaluate in different orders across different files. Declarative fallback chains and `.mendelrc` declaration order enforce one consistent precedence across the dependency graph in production.

#### Small boundaries and stub modules

When a variation needs to add a UI element inside a large parent component, copying the whole parent creates unnecessary duplication. Instead, place a minimal stub module in `base`, such as a React component returning `null`, render it from the parent, and put the real implementation at the same logical path in the variation. Every supporting helper stays inside the variation folder. `base` stays small and bundle size stays unchanged for users outside the variation. Give stub modules neutral names because `base` retains the `require()` path literal. See [Variations.md](Variations.md) for practical boundary guidelines.

### Variation fallback chains

Variations often share code with one another. Two common cases illustrate how fallback chains prevent duplication.

#### Shared layers for white-label sites

Hundreds of white-label sites can share a common custom-domain layer named `custom_domain`, while subsets share a dark theme named `theme_dark` or a regional notice named `regional_notice`. Each customer folder then overrides only what differs for that site.

```yaml
base-config:
    id: base
    dir: ./src/client/base
    outdir: ./build

variation-config:
    variation-dirs:
        - ./src/client/variations
    variations:
        custom_domain:
        theme_dark:
        regional_notice:
        acme_corp:
            - theme_dark
            - custom_domain
        globex_eu:
            - regional_notice
            - custom_domain
```

Resolution follows the declared order:

- `acme_corp` resolves `acme_corp`, then `theme_dark`, then `custom_domain`, then `base`.
- `globex_eu` resolves `globex_eu`, then `regional_notice`, then `custom_domain`, then `base`.

#### Sub-variations over a shared feature

A new feature variation named `new_ad_format_main` can introduce a controller, a sidebar update, and a vendor adapter, while three sub-variations each override only `views/ads.js`:

```
variations/
├── new_ad_format_main
│   ├── controllers
│   │   ├── more_money.js
│   │   └── sidebar.js
│   ├── vendor
│   │   └── more_money_platform.js
│   └── views
│       └── ads.js
├── new_ad_format_big
│   └── views
│       └── ads.js
├── new_ad_format_colorful
│   └── views
│       └── ads.js
└── new_ad_format_discreet
    └── views
        └── ads.js
```

```yaml
variation-config:
    variation-dirs:
        - ./src/client/variations
    variations:
        new_ad_format_main:
        new_ad_format_big:
            - new_ad_format_main
        new_ad_format_colorful:
            - new_ad_format_main
        new_ad_format_discreet:
            - new_ad_format_main
```

Three rules govern fallback chains:

1. **Declare shared folders above their dependents.** Declare each shared folder as its own entry in `variations`, above every variation that lists it in a fallback chain.
2. **Fallback chains are not recursive.** Listing `theme_dark` in `acme_corp`'s chain adds only the `theme_dark` folder. It does not import `theme_dark`'s own configured fallback list. Every shared layer a variation needs is listed explicitly, so a variation never inherits an unintended dependency silently.
3. **Mendel appends `base` last.** `base-config.dir` is always the final fallback in every chain.

The same explicit composition handles multi-module combinations across product sections:

```yaml
variation-config:
    variation-dirs:
        - ./src/client/variations
    variations:
        new_ads:
        new_news_module:
        new_video_module:
        sports:
            - new_news_module
            - new_video_module
            - new_ads
        news_only:
            - new_news_module
            - new_ads
        video_only:
            - new_video_module
        news_and_video:
            - new_news_module
            - new_video_module
```

Here `news_and_video` resolves `new_news_module`, then `new_video_module`, then `base`, without pulling in `new_ads` implicitly.

### Comparison to other strategies

Three alternatives are common for serving different code to different users. Each trades away core principles.

- **Runtime conditionals (`if (hasFeature)`).**
    - Conditionals ship every variant's code to every user, which bloats bundles and leaks gated or unreleased features.
    - Even with dynamic `import()`, runtime branching ships the flag loader, exposes variant chunk names in network requests, and adds extra network round trips as concurrent variations grow.
    - Scattered branches across shared files make cleanup error-prone and turn heavily branched files hard to read.
    - Developers can order `if` blocks differently in different files, creating inconsistent precedence.
- **Build-time conditional stripping.**
    - AST parsing and dead-code removal eliminate unused payload, but they keep every maintainability flaw of inline conditionals.
    - Stripping complicates the build toolchain, slows compilation, and still requires manual code edits to remove old flags.
    - Inline flags break simple `grep` and `diff` analysis and retain per-file conditional ordering ambiguity.
- **Git branches per variation.**
    - Every commit to the main branch causes every variation branch to drift across the whole repository. A sparse folder only needs attention when one of its few replaced files changes in `base`.
    - When a parent branch rebases, every child branch built on it becomes outdated and requires extra merge work.
    - Branches cannot serve multiple variations per request from one running Node.js server process for SSR.
    - Branches cannot compose multiple independent variations declaratively or declare multi-parent fallback chains.
    - Adding one long-lived branch per variation makes `grep` across active variations impossible from one working tree.

## Composing multiple variations and multilayer architecture

A request often activates more than one variation at the same time:

- A white-label site variation active alongside a gated feature or workspace rollout.
- A site refresh variation layered temporarily over an existing white-label site variation during preview.
- Multiple independent A/B experiment layers running in parallel.

In production, Mendel searches the full chain of the variation declared first in `.mendelrc`, then the chain of the next one. Precedence stays uniform across every module in the build.

### Multivariate and multilayer experimentation

In simple A/B testing, experiments are mutually exclusive. A user belongs to at most one experiment at a time, and product teams must divide 100% of traffic among themselves.

Multilayer experimentation divides traffic independently inside separate layers so every user participates in every layer at once:

```
+------------------+-----------------+------------------+
|   Bucket L1-A    |   Bucket L1-B   |   Bucket L1-C    |
|   30% of L1      |   30% of L1     |   30% of L1      |  Layer 1
+------------------+-----------------+------------------+

+-------------+-------------+-------------+-------------+
| Bucket L2-A | Bucket L2-B | Bucket L2-C | Bucket L2-D |
| 25% of L2   | 25% of L2   | 25% of L2   | 25% of L2   |  Layer 2
+-------------+-------------+-------------+-------------+

Note: all permutations are possible.
```

Yahoo used layers to increase parallel experimentation capacity across teams. Different teams ran experiments on different areas of the application independently without dividing a single 100% traffic pool. Each layered variation is compared with its own control group rather than analyzed as a cross-layer combination. Multivariate tests that measure interactions between two variables stay within one layer for statistical clarity.

### The permutation cost

Combining variations freely multiplies the number of distinct bundles an application can serve. Forty variations spread evenly across five layers, plus a control in each layer, yield `9^5 = 59,049` combinations. Running browser integration tests across 59,049 combinations is impractical. Pre-building 59,049 static bundles at CI time is slow and fails when external campaign tools reassign layers dynamically.

Most cross-layer errors appear only in production monitoring. Thrown JavaScript exceptions are straightforward to detect and fix, while visual regressions across overlapping layers are hard to detect and expensive to debug.

Teams face a clear trade-off:

1. Allow overlapping variations across layers and accept the engineering discipline required to keep variations isolated and monitor production.
2. Restrict variations to mutually exclusive pools and pay the product-coordination cost of sharing limited traffic.

Mendel's static outlets build `base`. Serving variations in production, whether single-variation or multi-variation, uses `mendel-outlet-manifest` and `mendel-middleware` to assemble any requested combination at runtime from pre-transformed modules, with zero payload overhead and full CDN caching.

## Implementation: build pipeline and runtime

Mendel runs as a modular two-process build pipeline in `mendel-pipeline`, paired with a lightweight production runtime in `mendel-core`, `mendel-middleware`, and `mendel-loader`.

### Build pipeline

The daemon, started with `mendel --watch` or embedded inside one-shot `mendel`, watches files, maintains per-environment caches, and processes every entry through five stages:

1. **Initialize and FileReader.** Watches paths under `base-config.dir` and `variation-dirs`, reads source bytes, and prioritizes `package.json` files so browser-field mappings are indexed early.
2. **IST (Independent Source Transform).**
    - Runs per-file transforms in parallel worker processes using plugins such as `mendel-transform-babel`, `mendel-transform-inline-env`, `mendel-transform-uglify`, `mendel-transform-less`, `mendel-parser-json`, and `mendel-parser-plaintext`.
    - Parses `require`, `import`, and CSS `@import` edges with `mendel-deps`.
    - Resolves multi-runtime targets across `main`, `browser`, and `module`, including conditional `exports`, `imports`, and `node-stdlib-browser` shims, using `mendel-resolver`.
3. **Waiter.** Holds entries until the full dependency graph for the active wave completes IST.
4. **GST (Graph Source Transform).** Executes graph-level transforms that inspect the assembled dependency graph. No built-in transform uses GST.
5. **End and CacheServer.** Marks entries complete and broadcasts updates over a Unix socket to connected clients, including CLI builds, `mendel-development-middleware`, and test runners.

On the client side, **generators** walk the registry to split vendor and lazy bundles with `mendel-generator-extract`, `mendel-generator-node-modules`, and `mendel-generator-prune`. **Outlets** emit final artifacts with `mendel-outlet-browser-pack`, `mendel-outlet-css`, `mendel-outlet-manifest`, and `mendel-outlet-server-side-render`.

### Mendel manifest

Pre-building one static bundle per permutation does not scale when an application has hundreds of white-label sites or thousands of multilayer combinations. Instead, `mendel-outlet-manifest` writes a JSON manifest per bundle containing each module's pre-transformed source, dependency map, variation directory, and content SHA-1, indexed by `normalizedId` and sorted by file path:

```json
{
    "indexes": {
        "./components/button": 0
    },
    "bundles": [
        {
            "id": "./components/button",
            "index": 0,
            "variations": [
                "src/client/base",
                "src/client/variations/partner_acme",
                "src/client/variations/partner_shared"
            ],
            "data": [
                {
                    "id": "./components/button",
                    "deps": { "react": "react" },
                    "file": "./src/client/base/components/button.jsx",
                    "variation": "src/client/base",
                    "source": "/* transformed and minified source for base */",
                    "sha": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4"
                },
                {
                    "id": "./components/button",
                    "deps": { "react": "react" },
                    "file": "./src/client/variations/partner_acme/components/button.jsx",
                    "variation": "src/client/variations/partner_acme",
                    "source": "/* transformed and minified source for partner_acme */",
                    "sha": "4e07408562bedb8b60ce05c1decfe3ad16b72230"
                },
                {
                    "id": "./components/button",
                    "deps": { "react": "react" },
                    "file": "./src/client/variations/partner_shared/components/button.jsx",
                    "variation": "src/client/variations/partner_shared",
                    "source": "/* transformed and minified source for partner_shared */",
                    "sha": "2c26b46b68ffc68ff99b453c1d30413413422d70"
                }
            ]
        }
    ]
}
```

At server startup, `mendel-core` loads the manifests into memory once. Production servers only need `mendel-config`, `mendel-core`, `mendel-middleware`, and `mendel-loader`. Build-time transform, generator, and outlet packages do not need to be installed in production.

### Mendel hash and runtime bundle serving

Once manifests are in memory, `mendel-core` resolves any combination of active variations synchronously and assigns each resolved bundle a deterministic content hash.

The hash design optimizes CDN caching. When a deployment modifies one file inside one variation, only bundles that include that file receive a new hash. Adding or removing an override can also change the URL of other bundles that contain that module. Bundles that contain none of the changed modules keep their URLs.

#### Four variations across two layers

![Four variations across two layers](Mendel-4-buckets-2-layers.svg)

In the graph above:

1. Four variations across two layers yield nine possible bundle combinations.
2. Changing file `F6` between deployments invalidates only the three bundles that include `F6`. The other six keep identical URLs.

Bundle URLs satisfy four requirements:

- Identical URL for every user receiving the same resolved modules.
- Cookie-less, so CDNs cache responses globally without `Vary` headers.
- Opaque, revealing no variation names, file paths, or user attributes.
- Compact.

`mendel-core` generates a version-2 binary hash encoded in URL-safe Base64. Each hash encodes five fields, like a Git tree hash evaluated dynamically at request time:

- The 6-byte `"mendel"` header.
- Version byte `2`.
- Integer branch indices for modules that have more than one variation entry, supporting over 65,000 variation entries per module.
- The 16-bit resolved file count.
- A 20-byte SHA-1 digest over the concatenated content hashes of every resolved module in walk order.

Source code and binary serialization details live in [packages/mendel-core](../packages/mendel-core).

#### A. Resolving bundle URLs on an HTML request

1. A page request arrives at the application server.
2. Application middleware determines the active variation IDs for the request from the hostname, user role, billing tier, account config, or experiment assignment service, then calls `req.mendel.setVariations(['partner_acme', 'admin_tools'])`.
3. `mendel-core` expands those IDs into ordered fallback chains in `.mendelrc` declaration order, walks the in-memory manifest for each bundle, and computes the bundle hash, such as `bWVuZGVsAgAA_woAXorelKkTdpi858lasbIQRS6SCfw`.
4. `req.mendel.getURL('main')` formats the asset route configured in `route-config.hash`, defaulting to `/mendel/:hash/:bundle`:
    - `/mendel/bWVuZGVsAgAA_woAXorelKkTdpi858lasbIQRS6SCfw/main`
    - Lazy-loaded bundles receive their own hashed URLs in the same way.
5. The HTML response references the initial bundle URLs directly or behind a CDN origin. Your application embeds a map of lazy bundle names to their hashed URLs for on-demand loading, and renders matching SSR markup via `req.mendel.resolver(...)`.

#### B. Serving the bundle

1. The browser requests the CDN URL for the asset.
2. On a cache miss, the CDN fetches the asset from the application server's Mendel route at `/mendel/<hash>/main`.
3. `mendel-middleware` decodes the hash, reconstructs the resolved module list against the in-memory manifest, and verifies the content digest. Any invalid hash or mismatched digest returns `404`.
4. For JavaScript bundles, `mendel-middleware` packs the resolved modules with `browser-pack`, dropping file and variation metadata and rewriting internal module IDs to integers while keeping `require()` path literals and exposed IDs. For CSS bundles configured with `serveAs: css`, it concatenates the resolved CSS entries in order.
5. The server responds with `Cache-Control: public, max-age=31536000`. The CDN caches the bundle and serves it to every user with the same resolved module tree.
