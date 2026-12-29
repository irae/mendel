# mendel-development-middleware

Express middleware for local development. Connects to a running `mendel --watch` daemon over its Unix socket, exposes `req.mendel` for variation selection and development SSR, and assembles requested variation bundles on demand with inline source maps.

For configuration and runtime usage, see [docs/Configuration.md](../../docs/Configuration.md) and [examples/full-example](../../examples/full-example).
