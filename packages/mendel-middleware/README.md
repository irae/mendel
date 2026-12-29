# mendel-middleware

Production Express middleware for Mendel. Loads pre-built manifests via `mendel-core` at startup, attaches `req.mendel` for per-request variation selection, content-addressed bundle URL generation, and production SSR via `mendel-loader`, and serves validated JS and CSS bundles with long-lived cache headers.

See [docs/Design.md](../../docs/Design.md), [docs/Configuration.md](../../docs/Configuration.md), and [examples/full-example](../../examples/full-example).
