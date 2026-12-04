# `node-modules-project`

One app whose dependencies exercise package resolution, transforms, and
production browser bundling. `stubs/` is staged as `node_modules/` by `stageFixture` —
a directory literally named `node_modules` cannot be committed.

| Stub             | Mirrors                                                                   | Shape exercised                                                                                                                                   |
| ---------------- | ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `fake-dual`      | a dual-package build with `main` pointing at `.cjs` and `module` at `.js` | browser/main runtimes must take the CJS entry and still record its `require()`s                                                                   |
| `helper-lib`     | a plain CJS dependency                                                    | resolution target of `fake-dual`'s CJS entry                                                                                                      |
| `fake-pkg-json`  | `elliptic` and the crypto-browserify chain under karma-mendel             | a JS entry that `require('../package.json')`, so the package emits a JS node and a `runtime: 'package'` node that the client graph walk must keep |
| `fake-router`    | `react-router@7` server runtime                                           | `process.env.hasOwnProperty(...)` through `mendel-transform-inline-env`, which must not try to inline the inherited function                      |
| `fake-selection` | a CommonJS dependency using `global.getSelection()`                       | the production vendor bundle must supply a scoped browser alias                                                                                   |

Entries are per test: `app/dual-package.js` for `dual-package-cjs.js`,
`app/package-json-require.js` for `package-json-require.js`,
`app/inline-env-router.js` for `inline-env-node-modules.js`, and
`app/browser-global.js` for `browser-global.js`. All build a vendor bundle
through `mendel-generator-node-modules`; each entry only requires the stubs it needs.
