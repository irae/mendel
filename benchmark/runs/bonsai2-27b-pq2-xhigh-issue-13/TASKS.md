# TASKS — Drop small deps with native Node equivalents (issue #13)

Libraries to remove upfront:
1. `uuid`
2. `xtend`
3. `urlsafe-base64`
4. `rimraf`
5. `glob`
6. `chalk`
7. `tmp`
8. `shasum`

Rules: commit once per package fix; run only that package's tests after commit;
fix+commit if failing. Full suite every 5 commits (5, 10, 15) + final run.

## 1. `uuid` → `crypto.randomUUID()`
 - [x] examples/planout-example  (app.js:9,27)

## 2. `xtend` → `Object.assign({}, a, b)`
 - [x] mendel-core (tree-hash-walker.js:67, tree-variation-walker.js:61)
 - [x] mendel-config (index.js:53, legacy/index.js:14)

## 3. `urlsafe-base64` → `Buffer` base64url
 - [x] mendel-core (tree-serialiser.js:65, tree-deserialiser.js:51)

## 4. `rimraf` → `fs.rmSync(..., {recursive:true, force:true})`
 - [x] root (package.json only — no code refs found)
 - [x] mendel-pipeline (test/helpers/index.js:45)
 - [x] mendel-transform-less (test/outlet-css.js:9-10)

## 5. `glob` → `fs.globSync` / `fs.promises.glob`
 - [x] mendel-mocha-runner (index.js)
 - [x] mendel-development (apply-extra-options.js)
 - [x] mendel-deps (test/js.js, test/css.js, test/edge-case1.js)

## 6. `chalk` → `util.styleText`
 - [x] mendel-pipeline (src/main.js, src/cli.js, src/cache/network/unix-socket.js, src/cache/client.js, src/pipeline.js, src/helpers/analytics/cli-printer.js)
 - [x] note: src/cache/client.js + src/pipeline.js use colors (extra refs, issue list incomplete)
 - [x] note: cli-printer.js:31 chalk.level on/off switch → use TTY/NO_COLOR detection via styleText auto-detect (small redesign)

## 7. `tmp` → `fs.mkdtempSync(path.join(os.tmpdir(), 'mendel-'))`
 - [x] mendel-manifest-extract-bundles (test/manifest-extract.js)
 - [x] mendel-development (test/post-process-manifest.js, validate-manifest.js)
 - [x] mendel-manifest-uglify (test/manifest-uglify.js)
 - [x] note: added fs.rmSync cleanup via process.on('exit') teardown (mirrors tmp)

## 8. `shasum` → `crypto.createHash('sha1')`
 - [x] mendel-development (mendelify-transform-stream.js:62)
 - [x] mendel-outlet-manifest (src/index.js:65)
 - [x] note: confirmed row.source / item.source are strings (tested sha equality)

Full-suite checkpoints: after commit 5, 10, 15, and a final run.
