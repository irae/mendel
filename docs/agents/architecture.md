# Mendel codebase architecture (for agents)

Technical reference for agents modifying or debugging the Mendel monorepo. Read alongside `packages/mendel-pipeline/src/` and `packages/mendel-core/`. Human-facing design and user guides live in [../Design.md](../Design.md), [../Variations.md](../Variations.md), and [../Configuration.md](../Configuration.md). Test conventions are in [tests.md](tests.md) and dual ESM/CJS resolution in [dual-package-cjs.md](dual-package-cjs.md).

## Process and data flow

```text
Daemon (mendel-pipeline)                    Client(s)
  FsWatcher (chokidar)                        CacheClient
  CacheManager -> MendelCache[ENV]   Unix     -> MendelOutletRegistry
  MendelPipeline per environment    socket    -> MendelGenerators
  TransformManager (2..4 workers)  <------>   -> MendelOutlets
  DepsManager (2 workers)
  CacheServer                                 Callers: BuildAll (CLI),
                                              BuildOnDemand (dev middleware,
                                              karma-mendel, mendel-mocha-runner)
```

One daemon owns filesystem watching, transforms, dependency resolution, and per-environment caches. Multiple clients (CLI builds, dev server, Karma, Mocha) connect over the Unix socket (`MENDEL_IPC`, default `.mendelipc`). Each environment (`MENDEL_ENV`) gets its own pipeline and cache, because an entry holds one transformed `source` and environments transform differently.

## Pipeline stages (`packages/mendel-pipeline/src/step/`)

Each environment creates a `MendelPipeline` (`packages/mendel-pipeline/src/pipeline.js`) chaining six steps via `done` events. Entries advance independently and never move backward; a newly discovered dependency enters as a new entry at step 1. From the Waiter on, entries move together, because a graph transform can add or remove dependencies.

1. **Initialize** (`step/initialize.js`): listens to `MendelCache.entryAdded` and enqueues entry IDs with `setImmediate`.
2. **FileReader** (`step/fs-reader/index.js`): reads raw bytes from disk (honoring `isBinary`). Skips entries that already carry `rawSource` (virtual entries).
3. **IST** (`step/ist.js`):
    - Resolves transform IDs for the entry's type, including parser type conversions (`parser-to-type`) and `node_modules` opt-ins (`include-node_modules` with an underscore, read at `packages/mendel-config/src/types-config.js`; the hyphenated spelling is silently ignored). A type with a parser runs its own transforms, then the parser, then the destination type's transforms.
    - Runs `mode === 'ist'` transforms via `TransformManager` (`max(2, min(4, cpus))` workers).
    - Runs `DepsManager` (2 workers, intentionally capped to keep `mendel-resolver`'s in-process resolution cache hot): `mendel-deps` parses JS/JSX/CJS/MJS (`@babel/parser` + `@babel/traverse`) and CSS `@import` (PostCSS), then `mendel-resolver` resolves each literal to `{ main, browser, module }`.
    - Calls `registry.addTransformedSource()`, requesting newly discovered dependencies from `cache` so the dependency graph self-assembles. Snapshots `istSource` and `istDeps`.
4. **Waiter** (`step/waiter.js`): holds entries until all known entries finish IST or error, tracking `waited` and `errored` sets. Drops changed IDs on `entryRemoved` so unchanged entries remain complete in `MendelCache`.
5. **GST** (`step/gst/index.js`): runs `mode === 'gst'` transforms once per entry per variation via `registry.getDependencyGraph()` and `explorePermutation()`. No active package ships a built-in GST transform.
6. **End** (`step/end.js`): marks `entry.done = true` and emits `doneEntry`; `CacheServer` broadcasts serialized entries (`addEntry`, `removeEntry`, `errorEntry`) with `totalEntries` to connected clients of that environment.

`FsWatcher` (`packages/mendel-pipeline/src/fs-watcher/index.js`) queues `package.json` files first, then other initial entries largest-first.

## Client sync states and error handling

`CacheClient` (`packages/mendel-pipeline/src/cache/client.js`) tracks three states: `'unsynced'`, `'synced'`, and `'synced-with-errors'`.

- `client.canServeRequest()` returns `true` for both `'synced'` and `'synced-with-errors'` (when `client.build()` can answer, including with an error bundle).
- `client.isRegistryComplete()` returns `true` only when `'synced'` with zero errors. Direct registry readers (`karma-mendel`, dev SSR, tests calling `registry.walk()`) must use this strict check so dropped errored entries do not silently fall back to another variation's file.
- In watch mode, build errors keep the daemon alive and `BuildOnDemand` returns an error bundle (`packages/mendel-pipeline/src/bundles/error-bundle.js`) environment-wide across all bundles (including CSS) until the error clears. One-shot `mendel` exits `1` on any entry error.

## Key data structures

### `Entry` (`packages/mendel-pipeline/src/cache/entry.js`)

Fields accumulate through the pipeline:

- Added on `addEntry`: `id`, `normalizedId`, `variation`, `runtime`, `type`, `_type`
- Added in `FileReader`: `rawSource`
- Added in `IST`: `source`, `deps` (per-runtime `{ main, browser, module }`), `map`, `istSource`, `istDeps`
- Serialized over IPC (`cache/server.js`): `{ id, normalizedId, variation, type, runtime, deps, source, map, rawSource }` (where `variation` is normalized to `variation.chain[0]` or base dir)

### `normalizedId`

Logical module path stripped of variation prefix, file extension, and trailing `/index`. `./src/base/square.js`, `./src/base/square.jsx`, and `./src/variations/blue/square/index.js` all normalize to `./square`. A `package.json` `main` or `browser` pointer maps its target to the package directory's ID (`_packageMap`). Grouping by `normalizedId` collects every file one `require()` literal can reach, which is how the walker spots a conflict: two active variations overriding the same module, a combination neither author tested (see [known-gaps.md](known-gaps.md)).

### `MendelCache` indices (`packages/mendel-pipeline/src/cache/index.js`)

- `_normalizedIdToEntryIds`: groups every variation file of one logical module
- `_packageMap`: `package.json` `browser` field remappings
- `_moduleAliasMap`: intra-package browser aliases
- `_depIgnoreMap`: `false`-valued browser exclusions (mapped to `_noop` in `MendelOutletRegistry`)

### Configuration loading (`packages/mendel-config/`)

- `require('mendel-config')(opts)` parses config without resolving transform/generator/outlet modules on disk (used by production `mendel-core` and `mendel-middleware`).
- `require('mendel-config').devConfig(opts)` resolves all configured plugins and fails fast on missing plugins (used by daemon, clients, dev middleware, karma, mocha).
- A non-empty config without `base-config` dispatches to `packages/mendel-config/legacy/`.

### Production manifest and v2 hash (`packages/mendel-core/`, `packages/mendel-outlet-manifest/`)

`mendel-outlet-manifest` writes `{ indexes, bundles }` JSON manifests with `{ id, deps, file, variation, source, sha, entry, expose, order, needsBrowserGlobal }`, sorted by file path.

`mendel-core` loads manifests at startup and encodes resolved trees into URL-safe Base64 v2 hashes (`tree-serialiser.js`, `tree-deserialiser.js`). The byte layout is in [packages/mendel-core/README.md](../../packages/mendel-core/README.md).

## Active package map (`packages/`)

### Core pipeline, config, and resolution

| Package              | Role                                                                          | Key entry points                                                      |
| -------------------- | ----------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| `mendel-config`      | Parses `.mendelrc` / `package.json#mendel`, env merge, validation             | `index.js`, `src/defaults.js`, `src/types-config.js`, `variations.js` |
| `mendel-deps`        | AST dependency extraction for JS/CJS/MJS and CSS `@import`                    | `src/javascript.js`, `src/css.js`                                     |
| `mendel-resolver`    | Multi-runtime module resolution (`exports`, `imports`, `browser`, `umd`)      | `index.js`                                                            |
| `mendel-pipeline`    | Build daemon, pipeline steps, worker pools, CLI, `BuildAll` / `BuildOnDemand` | `src/daemon.js`, `src/pipeline.js`, `src/cli.js`, `src/client/`       |
| `mendel-development` | Shared dev utilities: variation matching, chain resolution, proxy             | `variation-matches.js`, `resolve-variations.js`                       |

### Runtime serving and SSR

| Package                         | Role                                                                     | Key entry points                                              |
| ------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------- |
| `mendel-core`                   | In-memory manifest loader, variation/hash/server walkers, v2 binary hash | `trees.js`, `tree-variation-walker.js`, `tree-hash-walker.js` |
| `mendel-middleware`             | Express production middleware: `req.mendel`, hashed JS/CSS serving       | `index.js`                                                    |
| `mendel-development-middleware` | Express dev middleware backed by `BuildOnDemand`                         | `index.js`                                                    |
| `mendel-loader`                 | Production SSR `require()` hook over emitted SSR files                   | `loader.js`, `resolver.js`                                    |
| `mendel-exec`                   | Development SSR via Node `vm` context over live client registry          | `index.js`                                                    |

### Generators and outlets

| Package                            | Role                                                                           |
| ---------------------------------- | ------------------------------------------------------------------------------ |
| `mendel-generator-extract`         | Extracts lazy entry subgraphs from a parent `from` bundle                      |
| `mendel-generator-node-modules`    | Moves `node_modules` dependencies into a vendor bundle                         |
| `mendel-generator-prune`           | Post-generator removing dangling cross-bundle deps and remapping `expose` IDs  |
| `mendel-outlet-browser-pack`       | Browser JS via `browser-pack`, auto `global`/`process` shims, inline dev maps  |
| `mendel-outlet-css`                | CSS concatenation with optional PostCSS plugins                                |
| `mendel-outlet-manifest`           | Production JSON manifests with optional envify/uglify and `needsBrowserGlobal` |
| `mendel-outlet-server-side-render` | Extends manifest outlet; writes per-file SSR modules with `__mendel_require__` |

### Transforms, parsers, and test runners

- Transforms (all IST): `mendel-transform-babel`, `mendel-transform-buble`, `mendel-transform-inline-env`, `mendel-transform-istanbul`, `mendel-transform-uglify`.
- Parsers: `mendel-parser-json`, `mendel-parser-plaintext`, `mendel-transform-less`.
- Test runners: `karma-mendel`, `mendel-mocha-runner`.
- Legacy packages still in `packages/`: `mendel-treenherit` (Browserify variation transform), `mendel-manifest-extract-bundles` (v1 post-process utility), `mendel-manifest-uglify` (used by `mendel-outlet-manifest`). Frozen legacy: `legacy-packages/mendel-requirify`.

## Default browser shims

Default shims come from `node-stdlib-browser` plus a scoped `global` shim (`packages/mendel-pipeline/src/default-shims/node-stdlib-browser.js`). Production manifests mark browser modules needing `global` with `needsBrowserGlobal: true` so `mendel-middleware` wraps only affected bundles in `(function(){var global=window; ...})();`.
