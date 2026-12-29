# Mendel

Mendel is a build tool and runtime framework that serves different code to different users from one codebase without accumulating technical debt.

Standard bundlers such as webpack, Vite, and Rollup build one version of an application and leave per-user code differences to runtime conditionals or feature-flag SDKs. Those conditionals spread across files, ship unused code to every user, expose unreleased feature names in client bundles, and linger after a feature ships or ends. Mendel puts each variation in its own sparse directory tree that mirrors the base source tree. At build time Mendel compiles each variation into its own dependency graph. At request time Mendel selects the right modules for each user and serves a dedicated bundle with zero bytes of inactive code.

## What Mendel is for

- **Gated features.** Serve admin panels, paid-tier tools, or invite-only interfaces only to eligible users. Other users do not receive the feature code, and neither bundle URLs nor compiled production bundles contain gated feature names. Layering variations onto one bundle is cleaner and easier to maintain than managing multiple separate bundles, which Mendel also supports.
- **White-label sites.** Layer per-customer headers, footers, copy, themes, and custom modules over one core codebase. Shared layers compose custom-domain behavior or regional notices across hundreds of white-label sites from one repository.
- **Feature rollouts and feature toggles.** Enable a new feature for internal staff or selected accounts first, then expand by allowlist or percentage over time. When the rollout ends, promoting or cleaning up a variation is easier with Mendel than removing conditionals from shared code.
- **A/B testing at scale.** Short, simple A/B tests work with any tool. Long experiments with year-long holdbacks, also called back-buckets, and large codebases running dozens of overlapping experiments are hard to maintain with inline conditionals. Mendel keeps every experiment isolated, composable across layers, and free of payload overhead.
- **Cheap cleanup and no technical debt.** Removing a variation deletes its folder. Promoting a variation copies its files into `base` and deletes the variation folder. No developer greps the codebase for leftover `if` statements. This matters most on large teams, where developers hesitate to delete legacy code out of uncertainty. With Mendel you can disable a variation first, and deleting its folder later is guaranteed to remove only dead code.

## Mental model

A variation is a sparse replacement tree, not a git branch and not a runtime patch.

- A `base` directory holds the main application source tree.
- Each variation directory mirrors the logical paths of `base` and contains only the files that differ. You can organize variations across separate root folders such as `variations/` and `customers/`.
- A matching file in a variation replaces the whole module. Any missing file comes from an earlier layer or `base`.

![Variation tree resolution for admin and acme](docs/variation-tree-resolution.svg)

In the example above, an admin user visiting the `acme` white-label site receives both `admin` and `acme` layered over `base`. Every white-label customer reuses the same `admin` variation without duplicating admin code, while regular users never download the admin views or styles. Mendel resolves the tree virtually during builds and requests without writing a merged directory to disk. In this example, the admin UI is layered directly into the main application. That differs from a standalone admin panel served as a separate bundle, which Mendel also supports and is not shown in the diagram.

The same mechanism handles JavaScript, JSX, CSS, Less, JSON, plaintext, and server-rendered Node modules such as React SSR entry points or email templates.

See [docs/Variations.md](docs/Variations.md) for authoring patterns, stub modules, and variation lifecycle workflows, and [docs/Configuration.md](docs/Configuration.md) for `.mendelrc` details.

## How Mendel works

### Per-file builds and request-time resolution

Mendel builds, transforms, and compresses each file individually rather than compiling every variation combination ahead of time. A project with hundreds of white-label sites or thousands of multilayer combinations never pre-builds hundreds or thousands of static bundles. Instead, the build writes a manifest of already-transformed and compressed modules. Build times stay fast even as variations grow.

At server startup, Mendel loads those manifests into memory. On each request:

1. Your application selects the user's active variations from the hostname, user role, billing tier, account configuration, or an assignment service.
2. Mendel resolves the variation tree synchronously in memory with no disk or network I/O and computes a content-addressed hash URL such as `/mendel/<hash>/main`.
3. The hash encodes the resolved module tree and a SHA-1 digest of the module contents. It contains no variation names, file paths, cookies, or user identifiers.
4. The first request for a given variation combination merges the already-compressed modules into one bundle and serves it with `Cache-Control: public, max-age=31536000`. The CDN or cache then serves that same bundle to every subsequent user with the same combination, with no `Vary` header.

Because bundle URLs use consistent content hashing, deploys do not bust caches for untouched bundles. When a deploy edits a file, bundles that contain none of the changed modules keep the same URL and stay cached across deployments. Adding or removing an override can also change the URL of bundles that contain that module.

### Server-side rendering

Server-side rendering and other server-rendered modules such as email templates resolve through the same variation tree on each request. The server renders the same variation tree that the client bundle hydrates.

### Development workflow

Development runs a long-lived build daemon alongside your application server. The daemon watches source files, transforms changed files in parallel workers, and caches each file in memory while the dev server assembles requested variation bundles on demand. Development bundles interleave an inline source map and mnemonic variation path for each module in browser DevTools, and build errors render a code-frame error page in the browser until fixed.

### Scope boundary

Mendel builds and serves variation bundles. Your application owns variation selection and any analytics or measurement. Variations can come from a hostname table, a database flag, a user role, a rollout service, or an experimentation library such as [PlanOut](https://facebook.github.io/planout/). Mendel takes the resolved list of variation names and delivers the matching code.

## Documentation

- [Design document](docs/Design.md) explains the principles, performance and security guarantees, variation composition, manifest format, and hashing algorithm.
- [Variations guide](docs/Variations.md) covers day-to-day authoring, replacement boundaries, stub modules, code review diffs, promotion into `base`, and removal.
- [Configuration reference](docs/Configuration.md) documents `.mendelrc` keys, fallback chains, transforms, types, generators, outlets, bundles, and environment overrides.
- [Manifest validation](docs/ManifestValidation.md) explains module identity rules and deterministic transform requirements.
- [Dual ESM/CJS packages](docs/DualPackageCjs.md) covers `.cjs` and `.mjs` dependency resolution.
- [Examples](examples/README.md) shows how to run `examples/full-example` in development and production.
- [Development guide](DEVELOPMENT.md) and [Tests](docs/Tests.md) cover working inside this monorepo, linking packages into a consumer app, running tests, and publishing.
- [Release notes](RELEASE_NOTES.md) summarizes recent releases.

## Why it is called Mendel

[Gregor Mendel](https://en.wikipedia.org/wiki/Gregor_Mendel) established the foundations of genetics by studying observable traits across pea plants, such as seed shape, flower color, pod shape, and plant height. Mendel builds different application traits from one shared codebase.

Teams use this architecture for gated features, white-label sites, staged rollouts, and large-scale experimentation. The pattern originated at Yahoo in 2014 to support teams of 3 to 30 developers shipping concurrent experiments on large web applications.

## Roadmap

- **Agent skills for consumer apps.** Reusable skills that help coding agents create, review, promote, and remove Mendel variations in applications built with Mendel.
- **Hot module replacement.** Browser-side module hot-swapping driven by the existing incremental daemon cache and file watcher.

## Developing Mendel and contributions

Mendel is a pnpm and lerna monorepo targeting Node 22.22.2 or later. Install workspace dependencies with `pnpm install`. To point a consumer application at a local checkout, run `scripts/link-into-project.sh` from the consumer app directory. That script replaces each installed `mendel-*` and `karma-mendel` package with a symlink to `packages/<name>` here. See [DEVELOPMENT.md](DEVELOPMENT.md) for the full workflow and [docs/Tests.md](docs/Tests.md) for running tests.

Whitespace settings live in [.editorconfig](.editorconfig) and formatting rules in [.prettierrc.yml](.prettierrc.yml).

## License

Mendel is [MIT licensed](LICENSE).
