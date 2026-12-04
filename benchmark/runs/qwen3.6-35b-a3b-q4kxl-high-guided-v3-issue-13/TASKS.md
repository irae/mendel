# TASKS.md — Drop npm dependencies with native Node equivalents

## Dependencies

- [x] uuid → crypto.randomUUID()
  - [x] examples/planout-example/app.js
  - [x] examples/planout-example/package.json
- [x] xtend → Object.assign / spread
  - [x] packages/mendel-config/index.js
  - [x] packages/mendel-config/legacy/index.js
  - [x] packages/mendel-core/tree-hash-walker.js
  - [x] packages/mendel-core/tree-variation-walker.js
  - [x] packages/mendel-config/package.json
  - [x] packages/mendel-core/package.json
- [x] urlsafe-base64 → Buffer base64url
  - [x] packages/mendel-core/tree-deserialiser.js
  - [x] packages/mendel-core/tree-serialiser.js
  - [x] packages/mendel-core/package.json
- [x] rimraf → fs.rmSync with force:true
  - [x] packages/mendel-pipeline/test/helpers/index.js
  - [x] packages/mendel-transform-less/test/outlet-css.js
  - [x] legacy-packages/mendel-requirify/test/mendel-requirify.js
  - [x] legacy-packages/mendel-requirify/test/requirify.js
  - [x] package.json (root)
  - [x] packages/mendel-pipeline/package.json
  - [x] packages/mendel-transform-less/package.json
- [x] glob → fs.globSync / fs.promises.glob
  - [x] packages/mendel-mocha-runner/index.js
  - [x] packages/mendel-development/apply-extra-options.js
  - [x] packages/mendel-deps/test/css.js
  - [x] packages/mendel-deps/test/edge-case1.js
  - [x] packages/mendel-deps/test/js.js
  - [x] packages/mendel-mocha-runner/package.json
  - [x] packages/mendel-development/package.json
  - [x] packages/mendel-deps/package.json
- [x] chalk → util.styleText
  - [x] packages/mendel-pipeline/src/main.js
  - [x] packages/mendel-pipeline/src/cli.js
  - [x] packages/mendel-pipeline/src/cache/client.js
  - [x] packages/mendel-pipeline/src/cache/network/unix-socket.js
  - [x] packages/mendel-pipeline/src/helpers/analytics/cli-printer.js
  - [x] packages/mendel-pipeline/src/pipeline.js
  - [x] packages/mendel-pipeline/package.json
- [ ] tmp → fs.mkdtempSync
  - [ ] packages/mendel-development/test/post-process-manifest.js
  - [ ] packages/mendel-development/validate-manifest.js
  - [ ] packages/mendel-manifest-extract-bundles/test/manifest-extract.js
  - [ ] packages/mendel-manifest-uglify/test/manifest-uglify.js
  - [ ] package.json (root)
  - [ ] packages/mendel-development/package.json
  - [ ] packages/mendel-manifest-extract-bundles/package.json
  - [ ] packages/mendel-manifest-uglify/package.json
- [ ] shasum → crypto.createHash('sha1')
  - [ ] packages/mendel-development/mendelify-transform-stream.js
  - [ ] packages/mendel-outlet-manifest/src/index.js
  - [ ] packages/mendel-development/package.json
  - [ ] packages/mendel-outlet-manifest/package.json

## Global

- [ ] `npx prettier --check .` and `npx eslint .` silent
- [ ] Full suite matches baseline failures
- [ ] Every TASKS.md item checked
