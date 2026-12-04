# Task list — issue #13: Drop small dependencies with a native Node equivalent

Work libraries in the issue's order. One commit per package fix.
Run `pnpm --filter <package> test` after each package's commit.
Run the full suite every 5 commits.

## 1. uuid → crypto.randomUUID()
- [x] examples/planout-example

## 2. xtend → Object.assign({}, a, b)
- [x] mendel-core
- [x] mendel-config

## 3. urlsafe-base64 → Buffer native base64url
- [x] mendel-core

## 4. rimraf → fs.rmSync(path, { recursive: true, force: true })
- [x] root
- [x] mendel-pipeline
- [x] mendel-transform-less

## 5. glob → fs.globSync / fs.promises.glob
- [x] mendel-mocha-runner
- [x] mendel-development
- [x] mendel-deps

## 6. chalk → util.styleText (Node's defaults; no forced on/off)
- [x] mendel-pipeline

## 7. tmp → fs.mkdtempSync (+ rmSync teardown in tests)
- [x] mendel-manifest-extract-bundles
- [x] mendel-development
- [x] mendel-manifest-uglify
- [x] root

## 8. shasum → crypto.createHash('sha1')
- [x] mendel-development
- [x] mendel-outlet-manifest

## Full test suite (every ~5 commits)
- [x] run `pnpm run unit` — all packages pass (260/260, 22/22 suites);
  mendel-full-example:test fails with `mendel: command not found`
  (pre-existing broken root .bin/mendel symlink — mendel-pipeline is not a
  root dependency, so the hoisted .bin entry and examples/full-example
  PATH both dangle). Not related to this issue.

Notes:
- Fixtures under mendel-deps/test/fixtures/*/browser.js intentionally keep
  `require('glob')`/`import { test } from 'glob'` — they feed the tree-walker
  fixtures, not real deps.
- mendel-outlet-manifest has no test script (no test dir).
- planout-example has no test script (only build/development/production).

