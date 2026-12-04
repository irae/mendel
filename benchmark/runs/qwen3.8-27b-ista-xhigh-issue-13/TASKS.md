# Issue 13: Drop small dependencies with a native Node equivalent

Do NOT commit this file.

- [x] uuid → crypto.randomUUID()
    - [x] examples/planout-example
- [x] xtend → Object.assign
    - [x] mendel-core
    - [x] mendel-config
- [x] urlsafe-base64 → Buffer base64url
    - [x] mendel-core
- [x] rimraf → fs.rmSync
    - [x] root package.json (declared, no code refs found in root test files)
    - [x] mendel-pipeline
    - [x] mendel-transform-less
- [x] glob → node:fs glob
    - [x] mendel-mocha-runner
    - [x] mendel-development
    - [x] mendel-deps (tests only)
- [x] chalk → util.styleText
    - [x] mendel-pipeline
- [x] tmp → fs.mkdtempSync
    - [x] root package.json (declared, no code refs found in root test files)
    - [x] mendel-development
    - [x] mendel-manifest-extract-bundles
    - [x] mendel-manifest-uglify
- [x] shasum → crypto.createHash('sha1')
    - [x] mendel-development
    - [x] mendel-outlet-manifest
