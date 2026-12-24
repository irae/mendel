# Mendel

Mendel is a build tool and runtime framework that serves different code to different users from one codebase without accumulating technical debt.

Standard bundlers such as webpack, Vite, and Rollup build one version of an application and leave per-user code differences to runtime conditionals or feature-flag SDKs. Those conditionals spread across files, ship unused code to every user, expose unreleased feature names in client bundles, and linger after a feature ships or ends. Mendel puts each variation in its own sparse directory tree that mirrors the base source tree. At build time Mendel compiles each variation into its own dependency graph. At request time Mendel selects the right modules for each user and serves a dedicated bundle with zero bytes of inactive code.

## What Mendel is for

- **Gated features.** Serve admin panels, paid-tier tools, or invite-only interfaces only to eligible users. Other users do not receive the feature code, and neither bundle URLs nor compiled production bundles contain variation names. A stub module's `require()` path stays visible in the base bundle, so give stub modules neutral names.
- **White-label sites.** Layer per-customer headers, footers, copy, themes, and custom modules over one core codebase. Shared layers compose custom-domain behavior, dark themes, or regional notices across hundreds of white-label sites from one repository.
- **Feature rollouts and feature toggles.** Enable a new feature for internal staff or selected accounts first, then expand by allowlist or percentage over time without shipping a flag library to the browser. When the rollout ends, promote the variation into `base` or delete it.
- **A/B testing at scale.** Short, simple A/B tests work with any tool. Long experiments with year-long holdbacks, also called back-buckets, and large codebases running dozens of overlapping experiments are hard to maintain with inline conditionals. Mendel keeps every experiment isolated, composable across layers, and free of payload overhead.
- **Cheap cleanup and no technical debt.** Removing a variation deletes one folder and its `.mendelrc` entry. Promoting a variation copies its files into `base` and deletes the folder. No developer greps the codebase for leftover `if` statements.

## Mental model

A variation is a sparse replacement tree, not a git branch and not a runtime patch.

- A `base` directory holds the default source tree.
- Each variation directory under `variation-dirs` mirrors the logical paths of `base` and contains only the files that differ.
- Mendel identifies every module by its logical path without its file extension or a trailing `/index`. A matching file in a variation replaces the whole module. Any missing file falls through to the next folder in the variation's fallback chain, and finally to `base`.
- Declaring a variation in `.mendelrc` registers its folder and fallback chain. Application middleware decides which variations apply to a request.

Here is a `.mendelrc` snippet declaring a gated admin variation, a shared white-label layer, and a white-label site that builds on that layer:

```yaml
base-config:
    id: base
    dir: ./src/client/base
    outdir: ./build

variation-config:
    variation-dirs:
        - ./src/client/variations
    variations:
        admin_tools:
        brand_shared:
        partner_acme:
            - brand_shared
```

For `partner_acme`, Mendel resolves every module in order from `partner_acme`, then `brand_shared`, then `base`. Fallback chains are ordered folder lists rather than recursive inheritance. If another variation builds on `partner_acme`, it lists both `partner_acme` and `brand_shared` explicitly. Declare each shared folder as its own entry above every variation that lists it.

When a request activates more than one variation, production Mendel searches the full fallback chain of the variation declared earlier in `.mendelrc`, then the chain of the next one.

### Filesystem resolution

Mendel resolves the tree virtually during builds and requests without writing a merged directory to disk.

```
Bundle "base"                                          Bundle "partner_acme"
       ^                                                      ^
       |                resolution direction                  |
       |      ----------------------------------------->      |

src/client/base/           variations/partner_acme/    resolved/partner_acme/
├── components             ├── components              ├── components
│   ├── footer.jsx -----> X│   ├── footer.jsx ------------>├── footer.jsx **
│   ├── header.jsx -----> X│   └── header.jsx ------------>├── header.jsx **
│   └── sidebar.jsx        │                           │   └── sidebar.jsx
├── css                    ├── css                     ├── css
│   ├── app.css            │   │                       │   ├── app.css
│   └── theme.css ------> X│   └── theme.css ------------->└── theme.css **
├── main.jsx               │                           ├── main.jsx
└── views                  │                           └── views
    ├── dashboard.jsx      │                               ├── dashboard.jsx
    └── settings.jsx       │                               └── settings.jsx

** Files marked with ** come from variations/partner_acme/.
All other files fall through from earlier layers or src/client/base/.
```

The same mechanism handles JavaScript, JSX, CSS, Less, JSON, plaintext, and server-rendered Node modules such as React SSR entry points or email templates.

To add a new element inside a large shared component without copying the parent, place a small stub module in `base` that returns `null`, render it from the parent, and put the real implementation at the same logical path in the variation. See [docs/Variations.md](docs/Variations.md) for boundary rules, diffing workflows, and variation lifecycle patterns.

## How Mendel works

### Production serving

At build time, `mendel-outlet-manifest` writes per-bundle JSON manifests containing the pre-transformed source and dependency map for every variation of every module, keyed by `normalizedId`. At server startup, `mendel-core` loads those manifests into memory.

On each request:

1. Application middleware selects the user's variations from the hostname, user role, billing tier, account configuration, or an assignment service, then calls `req.mendel.setVariations(list)`.
2. `mendel-core` walks the in-memory manifest synchronously with no disk or network I/O and produces a content-addressed hash URL such as `/mendel/<hash>/main`.
3. The hash encodes the Mendel header, version, integer branch indices, file count, and a SHA-1 digest of the resolved module contents. It contains no variation names, file paths, cookies, or user identifiers.
4. When a browser or CDN requests that URL, `mendel-middleware` validates the hash against the manifest, packs only the resolved modules, and serves the response with `Cache-Control: public, max-age=31536000`.

Every user receiving the same resolved modules shares the same URL, so CDNs cache bundles globally with no `Vary` header. When a deploy changes one file in one variation, only bundles that include that file get a new hash. Adding or removing an override can also change the URL of other bundles that contain that module. Bundles that contain none of the changed modules keep their URLs.

### Server-side rendering

For isomorphic rendering and server-rendered modules, `mendel-outlet-server-side-render` emits variation-aware Node modules alongside a server manifest. In production, `mendel-loader` resolves `req.mendel.resolver(...)` calls against the active variation chain using native Node module loading. In production, Node must recognize the extension of every relative module that SSR loads. If any of them use `.jsx`, register the extension at server startup with `require.extensions['.jsx'] = require.extensions['.js']`. In development, `mendel-exec` executes modules from the live daemon cache. The server renders the same variation tree that the client bundle hydrates.

### Development workflow

Development runs two processes over a Unix socket configured by `MENDEL_IPC`, defaulting to `.mendelipc`:

1. The build daemon, started with `mendel --watch` from `mendel-pipeline`, watches source files, runs per-file transforms in parallel workers, resolves dependency graphs across runtimes, and maintains an incremental in-memory cache per environment.
2. The application server mounts `mendel-development-middleware`, which connects to the daemon and assembles requested variation bundles on demand.

Development bundles interleave an inline source map and `mendel://<project>/<path>` script identity per module. Browser DevTools show original source files under their mnemonic variation folder names. Build errors stay contained to the daemon and render a code-frame error page in the browser until fixed.

### Scope boundary

Mendel builds and serves variation bundles. Your application owns variation selection and any analytics or measurement. Variations can come from a hostname table, a database flag, a user role, a rollout service, or an experimentation library such as [PlanOut](https://facebook.github.io/planout/). Mendel takes the resolved list of variation names and delivers the matching code.

## Documentation

- [Design document](docs/Design.md) explains the principles, performance and security guarantees, variation composition, manifest format, and hashing algorithm.
- [Variations guide](docs/Variations.md) covers day-to-day authoring, replacement boundaries, stub modules, code review diffs, promotion into `base`, and removal.
- [Configuration reference](docs/Configuration.md) documents `.mendelrc` keys, fallback chains, transforms, types, generators, outlets, bundles, and environment overrides.
- [Manifest validation](docs/ManifestValidation.md) explains module identity rules and deterministic transform requirements.
- [Dual ESM/CJS packages](docs/DualPackageCjs.md) covers `.cjs` and `.mjs` dependency resolution.
- [Examples](examples/README.md) shows how to run `examples/full-example` in development and production.
- [Development guide](DEVELOPMENT.md) and [Tests](docs/Tests.md) cover working inside this monorepo, linking packages into a consumer app, running tests, and publishing.
- [Release notes](RELEASE_NOTES.md) summarizes recent releases.

## Why it is called Mendel

[Gregor Mendel](https://en.wikipedia.org/wiki/Gregor_Mendel) established the foundations of genetics by studying observable traits across pea plants, such as seed shape, flower color, pod shape, and plant height. Mendel builds different application traits from one shared codebase.

Teams use this architecture for gated features, white-label sites, staged rollouts, and large-scale experimentation. The pattern originated at Yahoo in 2014 to support teams of 3 to 30 developers shipping concurrent experiments on large web applications.

## Developing Mendel and contributions

Mendel is a pnpm and lerna monorepo targeting Node 22.22.2 or later. Install workspace dependencies with `pnpm install`. To point a consumer application at a local checkout, run `scripts/link-into-project.sh` from the consumer app directory. That script replaces each installed `mendel-*` and `karma-mendel` package with a symlink to `packages/<name>` here. See [DEVELOPMENT.md](DEVELOPMENT.md) for the full workflow and [docs/Tests.md](docs/Tests.md) for running tests.

Whitespace settings live in [.editorconfig](.editorconfig) and formatting rules in [.prettierrc.yml](.prettierrc.yml).

## License

Mendel is [MIT licensed](LICENSE).
