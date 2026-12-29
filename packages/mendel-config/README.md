# mendel-config

`mendel-config` loads, merges, normalizes, and validates Mendel configuration from `.mendelrc`, the `mendel` key in `package.json`, or a JavaScript options object. All Mendel packages share it so defaults, environment overrides, and path resolution stay consistent.

## Entry points

- `require('mendel-config')(options)` parses configuration without resolving transform, generator, or outlet packages on disk. Production servers running `mendel-core` and `mendel-middleware` use this entry point so build-only plugins do not need to be installed in production.
- `require('mendel-config').devConfig(options)` resolves every configured plugin and fails fast when a plugin is missing. The build daemon, build clients, development middleware, and test runners use `devConfig`.

## Precedence

1. Programmatic `options` object.
2. First matching `.mendelrc` or `package.json` `mendel` key found walking upward from `projectRoot`. Pass `{ config: false }` to skip file lookup.
3. Built-in Mendel defaults.

Environment blocks under `env.<name>` deep-merge over top-level configuration using `MENDEL_ENV || NODE_ENV || 'development'`.

For the full `.mendelrc` schema, see [docs/Configuration.md](../../docs/Configuration.md).
