# Known gaps, caveats, and open bugs (for agents)

Verified implementation caveats and bugs in Mendel 4.3.2. Check this file before touching the affected subsystems so you do not misdiagnose existing behavior or break assumptions.

## Confirmed bugs in current code

### Shared-folder ownership depends on `.mendelrc` declaration order

`packages/mendel-development/variation-matches.js` and `getVariation()` in `packages/mendel-pipeline/src/cache/index.js` assign a watched folder to the first declared variation whose chain contains that folder. If a shared folder is declared _after_ a variation that lists it in its fallback chain, production SSR throws `Cannot find module` and activating the shared layer alone resolves to `base`. Workaround documented in user docs: declare every shared folder as its own entry above every variation that lists it.

### Development and production disagree on multi-variation precedence

When two active variations (`alpha`, `blue`) both fall back to a shared folder (`shared`), production (`mendel-core/tree-variation-walker.js`) searches `alpha`'s full chain (`alpha`, `shared`) before `blue`, so `shared` wins over `blue`. Development (`packages/mendel-development/resolve-variations.js`) deduplicates folders across chains, causing `blue` to win instead.

### Development SSR follows `setVariations()` call order instead of `.mendelrc` order

In `packages/mendel-development-middleware/index.js` and `packages/mendel-exec/index.js`, calling `setVariations(['blue', 'alpha'])` vs `setVariations(['alpha', 'blue'])` resolves different modules in dev SSR, while the dev client bundle can resolve differently.

### Production SSR cannot load `.jsx` modules under plain Node

`mendel-outlet-server-side-render` writes transformed files preserving their `.jsx` extensions, and `mendel-loader` loads them via Node's native `Module` / `require()`. Any `.jsx` module in the server graph fails under plain Node unless the host server registers `require.extensions['.jsx'] = require.extensions['.js']` or renames outputs to `.js`.

### `include-node_modules` uses an underscore, not a hyphen

`packages/mendel-config/src/types-config.js:62` reads `type['include-node_modules']`. Writing `include-node-modules` (with a hyphen) is silently ignored. `examples/full-example/.mendelrc` currently has the hyphenated typo on `types.json`, `env.test.types.not-covered-js`, and `env.test.types.json`.

## Architectural caveats and TODOs in source

### GST uses `main`-only graph traversal and single-variation mode

`packages/mendel-pipeline/src/step/gst/index.js` carries `// FIXME GST can be difference for main and browser.` (walks `deps[literal].main` only) and `// We do not yet support multi-variation.` (processes one variation at a time). On `entryRemoved`, `clear()` resets `_processed` and replays GST permutations.

### `watchNextEnv` skips production pre-warming

`packages/mendel-pipeline/src/daemon.js` explicitly returns early for `production` (`if (nextEnv === 'production') return;`) under `MENDEL_BETA` because `CacheManager.sync()` seeding across environments can carry incompatible per-environment dependency graphs.

### No conflict resolution policy in `MendelVariationWalker`

`packages/mendel-core/tree-variation-walker.js` tracks `conflicts` and `conflictList` when multiple active variations override the same module, but `mendel-middleware` never checks or enforces a policy on `tree.conflicts`.

### `mendel-exec` VM boundary `instanceof` hazard

Development SSR executes modules inside a Node `vm` context (`packages/mendel-exec/index.js`). Objects constructed inside the VM fail `instanceof` checks against host-realm constructors. Production (`mendel-loader` using native `require()`) is unaffected.

### `MendelLoader.isSsrReady()` is a stub

In production (`packages/mendel-loader/loader.js`), `isSsrReady()` unconditionally returns `true`. If no SSR outlet/bundle is configured, failure surfaces only when `resolver()` is called.

### `mendel-outlet-css` dead `_preprocess` path

`packages/mendel-outlet-css` defines `_preprocess` for PostCSS import removal, but `perform()` does not invoke it. CSS `@import` edges are still tracked by `mendel-deps` and included in entry order.

### `CacheServer` / `CacheClient` IPC framing and back-pressure

`packages/mendel-pipeline/src/cache/network/unix-socket.js` exchanges JSON payloads over a Unix socket (`type: 'unix'` only; TCP `host`/`port` defaults are unimplemented) with no length-prefix framing or protocol version field, and `CacheClient` applies no back-pressure while indexing incoming entries.

### Sequential generators and fatal error exits

- `MendelGenerators.performAll()` runs generators sequentially in declaration order while `MendelOutlets.perform()` runs outlets in parallel via `Promise.all()`.
- Several daemon/build code paths call `process.exit(1)` directly on fatal errors, making non-CLI programmatic embedding fragile.
- `mendel-development-middleware` spawns a `BuildOnDemand` client internally without exposing a middleware-level shutdown hook.

### Legacy surfaces still in the repository

- `packages/mendel-config/legacy/` runs whenever a non-empty config omits `base-config`.
- `examples/planout-example` still uses the legacy v1 config and does not run on Mendel v4.
- `packages/mendel-config/src/defaults.js` keeps unused `build-dir`, `bundles.*.require`, `bundles.*.external`, and `bundles.*.sourcemap`; `packages/mendel-pipeline/src/cli.js` accepts an unused `-o/--outlet` flag.
- `packages/mendel-treenherit` and `packages/mendel-manifest-extract-bundles` are Browserify/v1-era packages; `legacy-packages/mendel-requirify` is frozen.
