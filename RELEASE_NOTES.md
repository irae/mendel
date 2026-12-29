# Mendel release notes

Curated summaries of what each release means for users, newest first and
capped to the last three versions. The commit-by-commit ledger lives in
[CHANGELOG.md](CHANGELOG.md) and in each package's own `CHANGELOG.md`.

## 4.3.2 (2026-12-04)

Production bundles served by `mendel-middleware` now provide a bundle-scoped
`global = window` binding whenever a browser module references `global`
(fixes [#19](https://github.com/irae/mendel/issues/19) via
[#20](https://github.com/irae/mendel/pull/20)). Previously, `mendel-middleware`
packed manifests directly and bypassed the development outlet's `global`
prelude, causing a `ReferenceError` in browsers without a pre-existing
`global`. Affected manifest entries mark `needsBrowserGlobal: true` and update
their content hash so immutable CDN caches do not serve stale output, while
unaffected bundles keep identical URLs.

## 4.3.1 (2026-11-13)

Production builds that inline environment variables
(`mendel-transform-inline-env`) no longer crash on code that calls methods on
`process.env` itself, such as react-router 7's
`process.env.hasOwnProperty("IS_RR_BUILD_REQUEST")`. Those calls used to fail
the whole build with Babel's "don't know how to turn this value into a node";
they now stay runtime calls. Every real `process.env.X` read still inlines to
its build-time value, or to `undefined` when unset.

## 4.3.0 (2026-08-19)

Production no longer needs transform, generator, or outlet packages on disk.
`require('mendel-config')` is that parse. The pipeline and other build tools
use `require('mendel-config').devConfig` and still fail if a plugin is missing.
If your app loaded plugins from config itself, switch that call to `.devConfig`.
Fixes [#16](https://github.com/irae/mendel/issues/16).
