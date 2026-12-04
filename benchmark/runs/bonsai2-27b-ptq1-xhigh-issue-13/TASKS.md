# Drop small dependencies with a native Node equivalent

Goal: remove npm deps that have clean native Node replacements (issue #13).
One commit per package fix, run only that package's tests. Every 5 commits run full suite.

## Libraries to remove (upfront)

- [x] 1. `uuid` → `crypto.randomUUID()`
  - [x] examples/planout-example
- [x] 2. `xtend` → `Object.assign({}, a, b)`
  - [x] mendel-config
  - [x] mendel-core
- [x] 3. `urlsafe-base64` → Buffer base64url
  - [x] mendel-core
- [x] 4. `rimraf` → `fs.rmSync(..., {recursive:true, force:true})`
  - [x] mendel-pipeline (test)
  - [x] mendel-transform-less (test)
  - [x] root (unused `rimraf` devDependency removed)
- [x] 5. `glob` → `fs.globSync` / `fs.promises.glob`
  - [x] mendel-mocha-runner
  - [x] mendel-development
  - [x] mendel-deps (test)
- [x] 6. `chalk` → `util.styleText`
  - [x] mendel-pipeline
- [x] 7. `tmp` → `fs.mkdtempSync` + added rmSync cleanup
  - [x] mendel-manifest-extract-bundles (test)
  - [x] mendel-development
  - [x] mendel-manifest-uglify (test)
- [x] 8. `shasum` → `crypto.createHash('sha1')`
  - [x] mendel-development
  - [x] mendel-outlet-manifest

## Not to be done (per issue)
- legacy-packages/mendel-requirify: `fs-extra`, `temp`, `rimraf`, `tmp` (excluded)
- `globals` in eslint.config.js (ESLint package, unrelated)
- fixture data in mendel-deps/test/fixtures (parser test data)
- root `tmp` / `temp` devDependencies (out of scope; only `rimraf` was in scope via "Used in: root")

## Commit tracking
1. uuid examples/planout-example  [x]
2. xtend mendel-config  [x]
3. xtend mendel-core  [x]
4. urlsafe-base64 mendel-core  [x]
5. rimraf mendel-pipeline (test)  <-- 5th commit: FULL SUITE [x]
6. rimraf mendel-transform-less (test)  [x]
7. glob mendel-mocha-runner  [x]
8. glob mendel-development  [x]
9. glob mendel-deps (test)  [x]
10. chalk mendel-pipeline  <-- 10th commit: FULL SUITE [x]
11. tmp mendel-manifest-extract-bundles (test)  [x]
12. tmp mendel-development  [x]
13. tmp mendel-manifest-uglify (test)  [x]
14. shasum mendel-development  [x]
15. shasum mendel-outlet-manifest  <-- 15th commit: FULL SUITE [x]
16. lockfile sync after removals  [x]
17. root: drop unused rimraf devDependency  [x]
