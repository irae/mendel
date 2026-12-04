# TASKS — Drop small npm dependencies with native Node equivalents

> Issue: https://github.com/irae/mendel/issues/13
> Node floor: >=22.0.0 everywhere, >=22.22.2 in mendel-pipeline.

## Overview

All replacements are pure native Node APIs, no new npm deps introduced.

## 1. uuid → crypto.randomUUID()

- [x] Remove `uuid` from `examples/planout-example/package.json`
- [x] Replace `require('uuid')` usage in `examples/planout-example/app.js` with `crypto.randomUUID()`
- [x] Verify build works
- [x] Run tests for `examples/planout-example` (noop — no test runner in example)

## 2. xtend → Object.assign

- [ ] Replace `require('xtend')` in `packages/mendel-core/tree-hash-walker.js`
- [ ] Replace `require('xtend')` in `packages/mendel-core/tree-variation-walker.js`
- [ ] Remove `xtend` from `packages/mendel-core/package.json`
- [ ] Replace `require('xtend')` in `packages/mendel-config/index.js`
- [ ] Replace `require('xtend')` in `packages/mendel-config/legacy/index.js`
- [ ] Remove `xtend` from `packages/mendel-config/package.json`
- [ ] Run tests for `packages/mendel-core`
- [ ] Run tests for `packages/mendel-config`

## 3. urlsafe-base64 → Buffer base64url

- [ ] Remove `urlsafe-base64` from `packages/mendel-core/package.json`
- [ ] Replace `URLSafeBase64.encode(buf)` in `packages/mendel-core/tree-serialiser.js` with `buf.toString('base64url')`
- [ ] Replace `URLSafeBase64.decode(str)` in `packages/mendel-core/tree-deserialiser.js` with `Buffer.from(str, 'base64url')`
- [ ] Remove the `urlsafe-base64` require/import from both files
- [ ] Run tests for `packages/mendel-core`

## 4. rimraf → fs.rmSync

- [ ] Replace `rimraf.sync()` in `packages/mendel-transform-less/test/outlet-css.js` with `fs.rmSync`
- [ ] Remove `rimraf` from `packages/mendel-transform-less` dependencies (if any)
- [ ] Replace `rimraf.sync()` in `packages/mendel-pipeline/test/helpers/index.js` with `fs.rmSync`
- [ ] Remove `rimraf` from test dependencies if present
- [ ] Run tests for `packages/mendel-transform-less`
- [ ] Run tests for `packages/mendel-pipeline`

## 5. glob → fs.globSync / fs.promises.glob

- [ ] Replace `globSync` in `packages/mendel-mocha-runner/index.js` with `fs.globSync`
- [ ] Replace `glob().then(...)` in `packages/mendel-development/apply-extra-options.js` with `fs.promises.glob()`
- [ ] Replace test-only `glob` usage in `packages/mendel-deps/test/` with `fs.globSync`
- [ ] Remove `glob` from `packages/mendel-mocha-runner/package.json`
- [ ] Remove `glob` from `packages/mendel-deps/package.json` (if test-only)
- [ ] Run tests for `packages/mendel-mocha-runner`
- [ ] Run tests for `packages/mendel-development`
- [ ] Run tests for `packages/mendel-deps`

## 6. chalk → util.styleText (mendel-pipeline)

- [ ] Replace `chalk` import in `packages/mendel-pipeline/src/main.js` with `util.styleText`
- [ ] Replace `chalk` import in `packages/mendel-pipeline/src/cli.js` with `util.styleText`
- [ ] Replace `chalk` import in `packages/mendel-pipeline/src/cache/network/unix-socket.js` with `util.styleText`
- [ ] Replace `chalk` import in `packages/mendel-pipeline/src/helpers/analytics/cli-printer.js` with `util.styleText`
- [ ] Redesign `cli-printer.js` color enable/disable logic (no direct styleText toggle; replace with stream-level detection via `validateStream`)
- [ ] Remove `chalk` from `packages/mendel-pipeline/package.json`
- [ ] Run tests for `packages/mendel-pipeline`

## 7. tmp → fs.mkdtempSync (with cleanup)

- [ ] Replace `tmp.dirSync().name` in `packages/mendel-manifest-extract-bundles/test/manifest-extract.js` with `fs.mkdtempSync` + manual `fs.rmSync` cleanup
- [ ] Replace `tmp.dirSync().name` in `packages/mendel-development/validate-manifest.js`
- [ ] Replace `tmp.dirSync().name` in `packages/mendel-development/test/post-process-manifest.js`
- [ ] Replace `tmp.dirSync().name` in `packages/mendel-manifest-uglify/test/manifest-uglify.js`
- [ ] Remove `tmp` from dependencies in affected packages (if any package.json lists it)
- [ ] Run tests for `packages/mendel-manifest-extract-bundles`
- [ ] Run tests for `packages/mendel-development`
- [ ] Run tests for `packages/mendel-manifest-uglify`

## 8. shasum → crypto.createHash('sha1')

- [ ] Replace `shasum(...)` in `packages/mendel-development/mendelify-transform-stream.js` with `crypto.createHash('sha1').update(...).digest('hex')`
- [ ] Verify input types (string/Buffer) at that call site
- [ ] Remove `shasum` from `packages/mendel-development` dependencies
- [ ] Replace `shasum(...)` in `packages/mendel-outlet-manifest/src/index.js` with `crypto.createHash('sha1')`
- [ ] Remove `shasum` from `packages/mendel-outlet-manifest` dependencies
- [ ] Run tests for `packages/mendel-development`
- [ ] Run tests for `packages/mendel-outlet-manifest`

---
_When all items above are checked `[x]`, the issue is resolved._
