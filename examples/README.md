# Examples

The `examples/` directory contains runnable applications in this pnpm workspace. Install workspace dependencies from the repository root first:

```bash
pnpm install
```

## Full example

`examples/full-example` is a React application demonstrating modern Mendel v4 configuration, variation fallback chains, Babel and UglifyJS transforms, and JSON parsing. It also covers CSS and RTL-CSS bundles, vendor and lazy bundle splitting, server-side rendering, and Karma tests.

### Development mode

Development runs two processes connected by a Unix socket. Start the build daemon in one terminal and the Express server in another:

```bash
cd examples/full-example
pnpm run builder
```

```bash
cd examples/full-example
pnpm run development
```

In development mode, Mendel builds variation bundles on demand with interleaved per-module inline source maps. The first request builds and caches the bundle. After that, saving a file updates both client bundles and server-side rendering on reload.

To start the development server, its build daemon, a test daemon, and Karma together with Foreman:

```bash
cd examples/full-example
pnpm start
```

### Production mode

Build the production manifests and SSR output, then start the production server:

```bash
cd examples/full-example
pnpm run build
pnpm run production
```

In production mode, `mendel-middleware` serves content-addressed bundles from memory and `mendel-loader` resolves SSR modules directly from disk. Rebuild before restarting the server to pick up source changes.

### Tests

Run the browser test suite once with an isolated test daemon:

```bash
cd examples/full-example
pnpm test
```

## PlanOut example

`examples/planout-example` shows [PlanOut](https://facebook.github.io/planout/) assignment code. Its legacy configuration does not run on Mendel v4.
