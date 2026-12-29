# mendel-outlet-server-side-render

Mendel outlet for production server-side rendering and server-rendered modules. Writes a server manifest and individual transformed Node modules under `<outdir>/<options.dir>`, rewriting relative requires when `requireTransform: true` so `mendel-loader` can resolve variations per request.

Configure one SSR outlet bundle per project in `.mendelrc`. See [docs/Configuration.md](../../docs/Configuration.md).
