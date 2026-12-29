# mendel-outlet-browser-pack

Mendel outlet that packs JavaScript bundles using `browser-pack`, automatically injecting `global` and `process` shims when needed and interleaving per-module inline source maps with `mendel://<project>/<path>` script URLs.

Use this outlet for development bundles; use [mendel-outlet-manifest](../mendel-outlet-manifest) for production. See [docs/Configuration.md](../../docs/Configuration.md).
