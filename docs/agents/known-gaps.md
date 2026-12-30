# Known gaps, caveats, and open bugs (for agents)

Verified implementation caveats and bugs in Mendel 4.3.2. Check this file before touching the affected subsystems so you do not misdiagnose existing behavior or break assumptions.

## Confirmed bugs in current code

### Shared-folder ownership depends on `.mendelrc` declaration order (#23)

`packages/mendel-development/variation-matches.js` and `getVariation()` in `packages/mendel-pipeline/src/cache/index.js` assign a watched folder to the first declared variation whose chain contains that folder. If a shared folder is declared _after_ a variation that lists it in its fallback chain, production SSR throws `Cannot find module` and activating the shared layer alone resolves to `base`. Workaround documented in user docs: declare every shared folder as its own entry above every variation that lists it.

### Development and production disagree on multi-variation precedence (#24)

When two active variations (`alpha`, `blue`) both fall back to a shared folder (`shared`), production (`mendel-core/tree-variation-walker.js`) searches `alpha`'s full chain (`alpha`, `shared`) before `blue`, so `shared` wins over `blue`. Development (`packages/mendel-development/resolve-variations.js`) deduplicates folders across chains, causing `blue` to win instead.

### Development SSR follows `setVariations()` call order instead of `.mendelrc` order (#25)

In `packages/mendel-development-middleware/index.js` and `packages/mendel-exec/index.js`, calling `setVariations(['blue', 'alpha'])` versus `setVariations(['alpha', 'blue'])` resolves different modules in dev SSR, while the dev client bundle can resolve differently.

### Production SSR cannot load `.jsx` modules under plain Node (#26)

`mendel-outlet-server-side-render` writes transformed files preserving their `.jsx` extensions, and `mendel-loader` loads them via Node's native `Module` / `require()`. Any `.jsx` module in the server graph fails under plain Node unless the host server registers `require.extensions['.jsx'] = require.extensions['.js']` or renames outputs to `.js`.

### Manifest-level `uglify` erases module source (#27)

`mendel-outlet-manifest` defaults to `uglify: true` and passes `root` to `mendel-manifest-uglify`. UglifyJS 3 rejects `root`, `manifest-uglify.js` ignores `result.error`, and every `source` becomes `undefined`. Working configs set `uglify: false` on the outlet and minify with `mendel-transform-uglify`.

### Malformed hash throws instead of returning an error (#28)

`MendelHashWalker._resolveBranch()` returns `{}` once the hash failed to decode, so `MendelWalker.find()` in `packages/mendel-core/tree-walker.js` throws a `TypeError` on `resolved.sha` for any module with more than one variation. `mendel-middleware` does not catch it, so a garbage hash URL errors instead of returning `404`.

### `mendel-mocha-runner` crashes without `--prelude` (#29)

`packages/mendel-mocha-runner/index.js` calls `options.prelude.forEach` with no default. It also runs on the loose `ready` event instead of `isRegistryComplete()`.

### `TransformManager` in-flight dedupe is inert (#30)

`packages/mendel-pipeline/src/transformer/index.js` searches and splices `_transforming` but never pushes to it.

## Architectural caveats and TODOs in source

### GST uses `main`-only graph traversal and single-variation mode

`packages/mendel-pipeline/src/step/gst/index.js` carries `// FIXME GST can be difference for main and browser.` (walks `deps[literal].main` only) and `// We do not yet support multi-variation.` (processes one variation at a time). On `entryRemoved`, `clear()` resets `_processed` and replays GST permutations.

### `watchNextEnv` skips production pre-warming

`packages/mendel-pipeline/src/daemon.js` returns early for `production` (`if (nextEnv === 'production') return;`) under `MENDEL_BETA` on the unconfirmed suspicion in its TODO that `CacheManager.sync()` seeding carries incompatible per-environment dependency graphs.

### Variation conflicts are counted but never reported

`packages/mendel-core/tree-variation-walker.js` resolves by lookup order and tracks `conflicts` and `conflictList` when multiple active variations override the same module, but `mendel-middleware` never checks `tree.conflicts`.

### `mendel-exec` VM boundary `instanceof` hazard

Development SSR executes modules inside a Node `vm` context (`packages/mendel-exec/index.js`). Objects constructed inside the VM fail `instanceof` checks against host-realm constructors. Production (`mendel-loader` using native `require()`) is unaffected.

### `MendelLoader.isSsrReady()` is a stub

In production (`packages/mendel-loader/loader.js`), `isSsrReady()` always returns `true`. If no SSR outlet/bundle is configured, failure surfaces only when `resolver()` is called.

### `mendel-outlet-css` dead `_preprocess` path

`packages/mendel-outlet-css` defines `_preprocess` for PostCSS import removal, but `perform()` does not invoke it. CSS `@import` edges are still tracked by `mendel-deps` and included in entry order.

### `CacheServer` / `CacheClient` IPC framing and back-pressure

`packages/mendel-pipeline/src/cache/network/unix-socket.js` exchanges `\u0004`-delimited JSON payloads over a Unix socket (`type: 'unix'` only; TCP `host`/`port` defaults are unimplemented) with no protocol version field, and `CacheClient` applies no back-pressure while indexing incoming entries.

### Sequential generators and fatal error exits

- `MendelGenerators.performAll()` runs generators sequentially in declaration order while `MendelOutlets.perform()` runs outlets in parallel via `Promise.all()`.
- Several daemon/build code paths call `process.exit(1)` directly on fatal errors, making non-CLI programmatic embedding fragile.
- `mendel-development-middleware` starts a `BuildOnDemand` client without exposing a middleware-level shutdown hook.

### Legacy surfaces still in the repository

- `packages/mendel-config/legacy/` runs whenever a non-empty config omits `base-config`.
- `examples/planout-example` still uses the legacy v1 config and does not run on Mendel v4 (#21).
- `build-dir` in `packages/mendel-config/src/defaults.js` and the bundle fields `require`, `external`, and `sourcemap` in `src/bundle-config.js` have no working v4 consumer; `packages/mendel-pipeline/src/cli.js` accepts an unused `-o/--outlet` flag.
- `packages/mendel-treenherit` and `packages/mendel-manifest-extract-bundles` are Browserify/v1-era packages; `legacy-packages/mendel-requirify` is frozen.
