# Issue 13 — remove small utility deps → native Node replacements

Process in order. Each top-level line = one library. Sub-lines = affected package(s) (one commit each).
Commit once per package fix; run that package's tests after; fix + re-commit until green.
Every 5 commits → run full suite (`pnpm run unit`).

## Plan
- Remove dep from the package's `package.json`
- Replace the call site(s) with the native equivalent
- `pnpm install` (sync pnpm-lock.yaml)
- Run `pnpm --filter <pkg> test` (or the package's test script)
- Commit

## Work items
- [x] `uuid` → `crypto.randomUUID()` (1/16)
  - [x] examples/planout-example
- [x] `xtend` → `Object.assign({}, a, b)` (3/16, done)
  - [x] mendel-core
  - [x] mendel-config
- [x] `urlsafe-base64` → Buffer `base64url` (4/16, done)
  - [x] mendel-core
- [x] `rimraf` → `fs.rmSync(..., {recursive:true, force:true})` (7/16, done)
  - [x] root
  - [x] mendel-pipeline
  - [x] mendel-transform-less
- [x] `glob` → `fs.globSync` / `fs.promises.glob` (10/16, done)
  - [x] mendel-mocha-runner
  - [x] mendel-development (fs.glob promise wrapper; fs.promises.glob is an AsyncGenerator in Node 22, not a Promise)
  - [x] mendel-deps
- [x] `chalk` → `util.styleText(styles, text)` (Node defaults; no level switch) (11/16, done)
  - [x] mendel-pipeline — `cli-printer.js` redesign: `chalk.level` switch → per-instance `_style()` honoring `enableColor` (plain text when off); nested `chalk.bold` inside `chalk.red`/`chalk.white` → segmented `styleText` calls
- [x] `tmp` → `fs.mkdtempSync(os.tmpdir(), 'mendel-xxx')` (13/16, done)
  - [x] root
  - [x] mendel-development (validate-manifest.js, test/post-process-manifest.js)
  - [x] mendel-manifest-extract-bundles
  - [x] mendel-manifest-uglify
- [x] `shasum` → `crypto.createHash('sha1').update(source).digest('hex')` (12/16, done; source verified string)
  - [x] mendel-development (mendelify-transform-stream.js)
  - [x] mendel-outlet-manifest

## Full-suite checkpoints (every 5 commits)
- [x] after commit 5 — all 18 package unit tests pass (260 asserts, 22 suites, 0 fail). Only `mendel-full-example:test` (Karma/browser) fails: pre-existing infra issue (`mendel: command not found`, missing workspace symlink + unstarted daemon), unrelated to dep removals.
- [x] after commit 10 — all 18 package unit tests green (0 fails, no 'not ok'); only pre-existing `mendel-full-example:test` (Karma/browser, unstarted daemon) fails.
- [x] final (work complete at commit 13) — all 18 package unit tests green (0 fails, no 'not ok'); only pre-existing `mendel-full-example:test` (Karma/browser, unstarted daemon) fails. All 8 deps removed from active workspace.

## Notes
- chalk `cli-printer.js` `chalk.level` (runtime on/off) has no direct `styleText` equivalent → small redesign, let `util.styleText` auto-detect TTY/NO_COLOR.
- `legacy-packages/mendel-requirify` uses rimraf/fs-extra/temp — out of scope (issue "looked at, not to be done").
- `packages/mendel-deps/test/fixtures/js/es5/foo/browser.js` requires `glob` only as fixture data — leave alone.
- root `rimraf` declared in devDeps; grep found no root call site — remove from root package.json.
- shasum: `crypto.createHash` does NOT stable-stringify non-string/Buffer like shasum did. Confirm arg is string/Buffer at both sites.
