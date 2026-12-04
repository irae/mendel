# Issue #13: Drop small dependencies with a native Node equivalent

Workflow: per library → per package: remove dep from package.json, fix all call sites, `pnpm install`, run package tests, commit (code + package.json + lockfile). Fix failures with follow-up commit. Full suite (`pnpm run unit`) every 5 commits. Never commit this file.

## 1. `uuid` → `crypto.randomUUID()`
- [x] examples/planout-example (`app.js:9,27`) — commit b1b79cd

## 2. `xtend` → `Object.assign({}, ...)`
- [x] packages/mendel-core (`tree-hash-walker.js:67`, `tree-variation-walker.js:61`) — commit da1a5f2
- [x] packages/mendel-config (`index.js:53`, `legacy/index.js:14`) — commit f6a5644

## 3. `urlsafe-base64` → Buffer `base64url`
- [x] packages/mendel-core (`tree-serialiser.js:65`, `tree-deserialiser.js:51`) — commit 521d56a

## 4. `rimraf` → `fs.rmSync(path, {recursive: true, force: true})`
- [x] root `package.json` (devDep declared, no code references) — commit d50b2e0d
- [x] packages/mendel-pipeline (`test/helpers/index.js:45`) — commit 2676534f
- [x] packages/mendel-transform-less (`test/outlet-css.js:9-10`) — commit 09c86d99

## 5. `glob` → `fs.globSync` / `fs.promises.glob`
- [x] packages/mendel-mocha-runner (`index.js` sync `fs.globSync`; `cli.js` has no glob usage) — commit bd903db9
- [x] packages/mendel-development (`apply-extra-options.js` — `fs.promises.glob` returns an AsyncGenerator, not a Promise; used `globFiles()` wrapper running `fs.globSync` inside `Promise.resolve().then()` to preserve the browserify `_pending`/`_ready` handshake; smoke-tested ignore/exclude/external with brace + `**` patterns) — commit 4cdae1b9
- [x] packages/mendel-deps (test-only: `test/js.js`, `test/edge-case1.js`, `test/css.js` — merged `globSync` into existing `fs` import; fixtures `es5/es6 foo/browser.js` are parser fixture data, not real usage) — commit 4a532764

## 6. `chalk` → `util.styleText` (Node default color detection; drop the `chalk.level` on/off switch feature)
- [x] packages/mendel-pipeline (all 6 source files: `main.js`, `cli.js`, `pipeline.js`, `cache/client.js`, `cache/network/unix-socket.js`, `helpers/analytics/cli-printer.js`) — commit 6022e31e
  - Nested chalk styles map to `util.styleText`: `blue.dim` → `styleText(['blue','dim'])`; `bgWhite.black` → `styleText(['bgWhite','black'])`; `white`+`bold` → nested calls.
  - `chalk.level` switch (constructor `enableColor` option in cli-printer, plus `cli.js` `new AnalyticsCliPrinter({ enableColor: true })`) dropped; color now follows `util.styleText` defaults (TTY/NO_COLOR/FORCE_COLOR). Verified rendered output matches chalk semantics; 260/260 tests pass.

## 7. `tmp` → `fs.mkdtempSync(path.join(os.tmpdir(), prefix))` + explicit `rmSync` cleanup
- [x] root `package.json` — commit 347f097c (unused devDep removed)
- [x] packages/mendel-development (`validate-manifest.js:55`, `test/post-process-manifest.js:12`) — commit bb9d5895
  - validate-manifest leaves the debug manifest readable after throwing (no cleanup there); test scratch dir cleaned on process exit.
- [x] packages/mendel-manifest-uglify (`test/manifest-uglify.js:15`) — commit a1c70806
- [x] packages/mendel-manifest-extract-bundles (`test/manifest-extract.js:15`) — commit 2c78304d
  - Test scratch dirs use `fs.mkdtempSync(path.join(os.tmpdir(), 'mendel-'))` with `fs.rmSync` on process exit.

## 8. `shasum` → `crypto.createHash('sha1').update(x).digest('hex')`
- [x] packages/mendel-development (`mendelify-transform-stream.js:62`) — commit 75505020 (`row.source` is the module source string)
- [x] packages/mendel-outlet-manifest (`src/index.js:65`) — commit 7869e318 (`item.source` is the manifest row source string)
  - Both use `crypto.createHash('sha1').update(source).digest('hex')`, identical output to the shasum package.

## Notes / footguns
- pnpm hoisted linker: a lib stays in node_modules while any workspace package declares it; run `pnpm install` after each package removal so tests reflect reality.
- `tmp` swap needs teardown cleanup (`fs.rmSync(dir, {recursive: true, force: true})`) since `tmp` auto-removed dirs on exit.
- `glob` promise form takes arbitrary user patterns; `fs.promises.glob` returns an AsyncGenerator (not a Promise of arrays) — wrap with `for await` or use `fs.globSync` inside a promise. Verified `fs.globSync` handles braces `{a,b}`, `**`, literal-missing → `[]`, and returns dirs+files like npm glob defaults.
- chalk `cli-printer.js:28` `chalk.level` switch: remove the feature; use `styleText` defaults (TTY/NO_COLOR auto).
- Do NOT touch `legacy-packages/mendel-requirify` (not in workspace).
- Do NOT commit TASKS.md.
