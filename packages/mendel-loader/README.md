# mendel-loader

Production server-side rendering loader for Mendel. Uses `mendel-core`'s in-memory server manifest to resolve `require()` calls per request against pre-built variation modules emitted by `mendel-outlet-server-side-render`.

Used internally by [mendel-middleware](../mendel-middleware) via `req.mendel.resolver(...)`.
