# TASKS — Drop small deps for native Node equivalents (issue #13)

Do NOT commit this file. One commit per (library, package) fix, run that
package's tests after each commit, full suite every 5 commits.

## Libraries (all done)
- [x] uuid -> crypto.randomUUID()
  - [x] examples/planout-example (commit 1)
- [x] xtend -> Object.assign
  - [x] mendel-config (commit 2)
  - [x] mendel-core (commit 3)
- [x] urlsafe-base64 -> Buffer base64url
  - [x] mendel-core (commit 4)
- [x] rimraf -> fs.rmSync
  - [x] mendel-pipeline (test/helpers/index.js) (commit 5)
  - [x] mendel-transform-less (test/outlet-css.js) (commit 6)
  - [x] root (package.json devDependency, commit 7)
- [x] glob -> fs.globSync / fs.promises.glob
  - [x] mendel-mocha-runner (commit 8)
  - [x] mendel-development (apply-extra-options.js) (commit 9)
  - [x] mendel-deps (tests) (commit 10)
- [x] chalk -> util.styleText (node defaults; chalk.level feature goes away)
  - [x] mendel-pipeline
- [x] tmp -> fs.mkdtempSync (add explicit fs.rmSync cleanup in teardown)
  - [x] mendel-development
  - [x] mendel-manifest-extract-bundles
  - [x] mendel-manifest-uglify
  - [x] root (package.json devDependency, commit 17)
- [x] shasum -> crypto.createHash('sha1')
  - [x] mendel-development
  - [x] mendel-outlet-manifest

## Full suite check (every 5 commits)
- [x] after commit 5
- [x] after commit 10
- [x] after commit 15
- [x] final full suite

## Progress
Commit counter: 17. Done — all 8 deps dropped.
Full suite green after commit 5, commit 10, commit 15, and final (commit 17).

## Notes
- pnpm install per package.json change; targeted lockfile diff.
- lint-staged runs prettier --write + eslint --fix on commit; verify before.
- implicit-dependencies flags undeclared require; builtins (crypto, fs, os, util) are fine.
- karma full-example needs node_modules/mendel-pipeline workspace link (env gap). Restored it; karma passes 12/12.
- glob: fs.globSync never matches dotfiles named in pattern (old glob did). Code fallbacks mitigate.
- Out of scope: legacy-packages/mendel-requirify (not a workspace, not in test suite) still requires rimraf — left alone.
- Out of scope: mendel-deps test fixture (fixtures/js/es5/foo/browser.js) has require('glob') as deliberate test data for the implicit-dependencies ESLint rule — not a real dep.
- Branch: bonsai2-27b-ptq1-f16-xhigh-issue-13
