# TASKS — Drop small deps for native Node equivalents (issue #13)

Work order: library by library. Within a library, package by package.
Flow per package: fix call sites + remove dep from package.json → commit → run that package's tests → fix+recommit if failing.
Full suite after every 5 commits.

## Libraries

- [x] `uuid` → `crypto.randomUUID()`
    - [x] `examples/planout-example` — app.js:9,27; no tests
- [x] `xtend` → `Object.assign({}, a, b)`
    - [x] `mendel-config` — index.js:4,53; legacy/index.js:7,14
    - [x] `mendel-core` — tree-hash-walker.js:8,67; tree-variation-walker.js:8,61
- [x] `urlsafe-base64` → `Buffer` base64url
    - [x] `mendel-core` — tree-serialiser.js:10,65; tree-deserialiser.js:7,51
- [x] `rimraf` → `fs.rmSync`
    - [x] `root` — package.json devDep only (no call sites)
    - [x] `mendel-pipeline` — test/helpers/index.js:3,45
    - [x] `mendel-transform-less` — test/outlet-css.js:3,9,10
    - note: full-suite karma `mendel-full-example:test` fails locally (mendel: command not found) — pre-existing env, not a regression
- [x] `glob` → `fs.globSync` / `fs.promises.glob`
    - [x] `mendel-mocha-runner` — index.js:24, cli.js; no tests
    - [x] `mendel-development` — apply-extra-options.js:19,42,64
    - [x] `mendel-deps` — test only: js.js:8,37; edge-case1.js:8; css.js:8 (keep fixture `test/fixtures/js/es5/foo/browser.js`)
    - note: `fs.promises.glob` is an async generator, not a Promise → wrapped `fs.glob` callback form in `mendel-development`
- [x] `chalk` → `util.styleText`
    - [x] `mendel-pipeline` — main.js:31; cli.js:74; cache/network/unix-socket.js:71,76; helpers/analytics/cli-printer.js:9,10,28,57,129,139,146,156,157
    - note: multi-style (`.dim`, `.bgWhite.black`, nested `.bold`) use `styleText(['a','b'], s)`; dropped `chalk.level` (no on/off equiv — `styleText` auto-strips styles when output is not a TTY)
- [x] `tmp` → `fs.mkdtempSync` (+ cleanup)
    - [x] `root` — package.json devDep only (no call sites)
    - [x] `mendel-manifest-extract-bundles` — test/manifest-extract.js:8,15
    - [x] `mendel-development` — validate-manifest.js:7,55; test/post-process-manifest.js:8,12
    - [x] `mendel-manifest-uglify` — test/manifest-uglify.js:8,15
    - note: test files + runtime create via `fs.mkdtempSync(path.join(TMPDIR||'/tmp','mendel-'))`; tests clean via `process.on('exit')` rmSync; validate-manifest leaves dir (holds the debug manifest, daemon keeps running)
- [x] `shasum` → `crypto.createHash('sha1')`
    - [x] `mendel-development` — mendelify-transform-stream.js:6,62
    - [x] `mendel-outlet-manifest` — src/index.js:5,65; no tests
    - note: shasum args are always source-code strings → `createHash('sha1').update(s, 'utf8').digest('hex')`; verified identical to shasum for string/utf8/buffer

## Notes / gotchas

- `xtend` never mutates either input → first arg must be a fresh object: `Object.assign({}, a, b)` or `{...a, ...b}`.
- `rimraf` no-ops on missing path; `fs.rmSync` throws → use `{recursive: true, force: true}`.
- `tmp` auto-removes dirs on exit; native mkdtemp doesn't → add `fs.rmSync(dir, {recursive:true, force:true})` in teardown.
- `shasum` stable-stringifies non-string/Buffer args; confirm call args are string/Buffer.
- chalk level switch (cli-printer.js:28) has no direct `styleText` equiv — redesign, don't force on/off.
- legacy-packages is NOT a workspace → out of scope.
