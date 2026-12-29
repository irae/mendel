# mendel-exec

Executes variation-resolved modules in Node.js from a live Mendel client registry inside a `vm` context. Used by `mendel-development-middleware` for development SSR and by `mendel-mocha-runner` for server-side tests.

For production SSR using native Node `require()`, see [mendel-loader](../mendel-loader).
