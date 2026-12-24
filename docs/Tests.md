# Mendel tests

Unit tests and linting run locally with no private repository access.

## File organization

- Package tests live under each package's `test/` directory, and legacy root tests live under root `test/`.
- Each test file targets one source file or one cohesive behavior.
- Stubs and fixtures live in subdirectories under `test/fixtures/`.
- All `build/` and `.mendel-runs/` directories are ignored in `.gitignore` so generated output never lands in commits.

## Test fixtures

Mendel is a bundler, so most tests need a small project on disk rather than a mock. Prefer a few realistically shaped fixtures over one fixture per assertion. A fixture that combines several related shapes the way a real application does covers more behavior and stays recognizable to a reader. `examples/full-example` is the reference for a realistic project.

### Where a fixture lives

There are three kinds of fixtures:

- **Project fixture.** A tree with a `.mendelrc`, base directory, variation directories, and stub `node_modules/`. Put it in `test/fixtures/<name>/` of the lowest package in the dependency graph that needs it, following the order `mendel-config`, `mendel-deps`, `mendel-resolver`, `mendel-pipeline`, and outlets. Packages higher in the graph reuse it by relative path instead of copying it. The reverse direction is not allowed.
- **Package-shape catalog.** A `node_modules/`-only tree of stub packages mirroring real npm packages to exercise resolution rules such as `exports`, `imports`, and legacy `browser` and `main` fields. These catalogs live in `mendel-resolver` and are shared upward.
- **Unit input.** One or two files fed directly to a single module, such as manifest JSON snapshots, parser inputs, or config inputs. Keep unit inputs local to their package rather than shared.

If a fixture has a root `.mendelrc` or `package.json`, share it. If it feeds a single module's parse or serialize step, keep it local.

Fixtures never ship in npm tarballs because every package uses a `files` whitelist in its `package.json`, so reading fixtures across packages has no publish cost.

### Staging read-only fixtures

Fixtures are read-only. Stage a fixture before running a real build with `stageFixture()` from `packages/mendel-pipeline/test/helpers`:

```js
const { stageFixture, runBuild, baseYaml } = require('./helpers');
const appPath = stageFixture(
    path.resolve(__dirname, './fixtures/parser-project'),
    'parser-coverage-missing'
);
```

`stageFixture()` creates `test/.mendel-runs/<run name>/`, which is gitignored and shaped like a project root. It adds one symlink per top-level child of the fixture, plus real writable `.mendelrc`, `.mendelipc`, and `build/` paths alongside them. Generated output stays out of the repository, parallel tests share one fixture without racing, and failures remain inspectable at a short relative path.

Three constraints apply:

- Link each child of the fixture separately, never the fixture root, because Node resolves `node_modules` by walking upward from the requiring file.
- Store fixture dependencies under `stubs/` and stage them as `node_modules/`, since a literal `node_modules` directory cannot be committed.
- Pass `{ copy: true }` for tests that mutate sources, such as breaking a file to test watch-mode recovery. Never write through a symlink into a fixture.

Another package's fixture stages the same way by passing `runRoot: __dirname` so output stays under the consuming package. See `packages/mendel-development-middleware/test/middleware.js`.

Name fixtures after their intent rather than numbers. Give each fixture root a `README.md` stating its invariant, its consumers, and any real npm package version it mirrors. See `packages/mendel-resolver/test/fixtures/imports/README.md`. When one fixture backs several assertions, keep expectations in `expect/<case>.json` and drive them from a case table, as in `packages/mendel-resolver/test/all.js`.

## End-to-end daemon and client tests

Some behaviors exist only across two processes: daemon lifecycle, watch-mode recovery, transform error propagation into bundles, client sync transitions, and one-shot exit codes. Test those behaviors with a real daemon and client over a scratch socket rather than mocks. Keep narrower checks such as resolver rules, config keys, and parsers in the package's own `test/` suite.

Drive `BuildOnDemand` with `noout: true`, `resolveVariations()`, and `client.build(bundleId, variations)` the same way `packages/mendel-development-middleware/index.js` does.

`examples/full-example` is a thorough end-to-end target. Its `.mendelrc` exercises variation fallback chains where `bucket_D` falls back to `partner_C`, a missing variation directory, Babel, UglifyJS, and Istanbul transforms, and JSON parsing converting `json` to `js`. It also covers CSS and RTL-CSS outlets, extract and `node_modules` generators, a `browser`-field dual package, a lazy bundle, SSR and manifest outlets in `production`, and a separate `test` environment type map.

```js
const ipcPath = path.join(os.tmpdir(), `mendel-probe-${process.pid}.sock`);
const appPath = path.resolve(__dirname, '../../../examples/full-example');

const daemon = spawn(process.execPath, [cliPath, '--watch'], {
    cwd: appPath,
    env: Object.assign({}, process.env, {
        MENDEL_IPC: ipcPath,
        MENDEL_ENV: 'development',
        NODE_ENV: 'development',
    }),
    stdio: ['ignore', 'ignore', 'pipe'],
});
// The daemon reports transform failures on stderr; capture it to assert on.
daemon.stderr.on('data', (d) => (stderr += d));
await waitFor(() => fs.existsSync(ipcPath));

// mendel-config defaults projectRoot to process.cwd()
process.chdir(appPath);
const BuildOnDemand = require('mendel-pipeline/client');
const client = new BuildOnDemand({
    environment: 'development',
    noout: true,
    verbose: false,
});
client.run();

await waitFor(() => client.canServeRequest());
const vars = resolveVariations(client.config.variationConfig.variations, [
    'bucket_A',
]);
const output = await client.build('main', vars);

// ... mutate a source file, then watch the client leave and re-enter sync ...

client.exit();
daemon.kill('SIGKILL');
fs.unlinkSync(ipcPath);
```

Key rules for daemon and client tests:

- **Always use a scratch socket.** `MENDEL_IPC` defaults to `.mendelipc` in the project root, which attaches silently to any running local daemon. Put scratch sockets in `os.tmpdir()` because Unix socket paths truncate near 104 bytes without raising an error.
- **Poll with a deadline and raise the timeout.** Because there is no single completion callback, poll a readiness check on an interval with a deadline, or listen for the `ready` and `change` events re-emitted by the client. A `full-example` build takes tens of seconds, so raise the tap timeout well past tap's default.
- **Pick the right readiness check.** The two checks are not interchangeable:
    - `client.canServeRequest()` returns `true` as soon as `client.build()` can answer, including with an error bundle. Use this when asserting on `build()` output during error cases.
    - `client.isRegistryComplete()` returns `true` only when `client.getSyncState() === 'synced'` and every entry is present without errors. Any test or consumer reading `client.registry` directly must use this check because an errored entry is dropped from the registry and could otherwise resolve to another variation's file.
    - `client.getSyncState()` returns `'unsynced'`, `'synced'`, or `'synced-with-errors'`.
- **Drain streams.** `client.build()` resolves to a string or a Stream depending on the outlet.
- **Test one-shot mode directly.** Running `packages/mendel-pipeline/src/cli.js` without `--watch` exits `1` when any entry fails to transform and `0` on a clean build.
- **Always clean up.** Restore mutated files, kill the daemon, and unlink the scratch socket in `teardown` and in a `process.on('exit')` guard.

See `packages/mendel-pipeline/test/error-handling.js` for a complete automated test using this pattern.

## Event-order bugs

Some bugs do not show up in single-state unit assertions because each function behaves as coded in isolation. The defect is a missing transition between two async events.

For example, `packages/mendel-pipeline/src/cache/client.js` previously cleared its synced state on `removeEntry` while only re-checking readiness inside `addEntry`. Deleting a watched file emits `removeEntry` with no following `addEntry`, leaving the client stuck in `unsynced` until an unrelated edit happened. See `packages/mendel-pipeline/test/delete-unsync.js`.

Verify fixes for event-order bugs with a red-green functional test driving a real daemon, real file operations, and real event listeners such as `client.once('change', ...)` rather than interval polling.

## Running tests

When developing against a consumer app, link local packages using the symlink script in [DEVELOPMENT.md](../DEVELOPMENT.md).

Run tests from the monorepo root:

```bash
pnpm test                       # Prettier, ESLint, and all package unit tests
pnpm run static                 # Prettier and ESLint only
pnpm run unit                   # All package unit tests
pnpm --filter <package> test    # Unit tests for one package
pnpm run unit-legacy            # Legacy root test/*.js suites
```

Run a single test file inside a package:

```bash
cd packages/<package> && ../../node_modules/.bin/tap test/<file>.js --allow-incomplete-coverage
```

Run coverage across packages:

```bash
pnpm run coverage               # CLI coverage summary
pnpm run coverage-html          # LCOV report
```

To verify coverage for each test file individually against its own source files:

```bash
pnpm run coverage-all-individualy
```
