# Mendel configuration

The Mendel CLI, build pipeline, runtime middleware, and standalone packages share one configuration format. Mendel loads configuration by walking upward from `projectRoot`. In each directory it checks `.mendelrc`, then the `mendel` key in `package.json`, and stops at the first match.

Override the `.mendelrc` filename with the `MENDELRC` environment variable. `.mendelrc` may be YAML or JSON. A programmatic options object overrides discovered file configuration, while `projectRoot` resolves to the directory containing the discovered config file. Pass `{ config: false }` programmatically to skip file lookup.

## Loading configuration in production and builds

`mendel-config` exposes two entry points:

- `require('mendel-config')(options)` parses configuration without resolving transform, generator, or outlet packages on disk. Production servers running `mendel-core` and `mendel-middleware` from pre-built manifests use this path so build-only plugins do not need to be installed in production.
- `require('mendel-config').devConfig(options)` resolves every configured transform, generator, and outlet package and fails fast if any plugin is missing. The daemon, build clients, development middleware, and test runners use `devConfig`.

A Mendel v4 configuration requires `base-config`. If a non-empty config file omits `base-config`, `mendel-config` falls back to its legacy v1 parser.

Top-level keys are filtered against the known configuration schema. Unknown top-level keys are ignored, and unknown options inside a bundle definition throw a validation error.

## Environment selection

Mendel selects its active environment from:

```
MENDEL_ENV || NODE_ENV || 'development'
```

`MENDEL_ENV` takes precedence over `NODE_ENV`. Top-level settings define the base configuration, usually development. Entries under `env.<name>` deep-merge over the top-level configuration before normalization.

## Minimal configuration

```yaml
base-config:
    id: base
    dir: ./src/client/base
    outdir: ./build

variation-config:
    variation-dirs:
        - ./src/client/variations
    variations:
        admin_tools:
        custom_domain:
        acme_corp:
            - custom_domain

transforms:
    javascript-sources:
        plugin: mendel-transform-babel
        options:
            presets:
                - '@babel/preset-env'
                - '@babel/preset-react'

types:
    js:
        glob:
            - '**/*.{js,jsx}'
        transforms:
            - javascript-sources

outlets:
    - id: javascript-bundle
      plugin: mendel-outlet-browser-pack
    - id: manifest
      plugin: mendel-outlet-manifest
      options:
          envify: false
          uglify: false

bundles:
    main:
        outlet: javascript-bundle
        outfile: main.js
        entries:
            - ./main.jsx

env:
    production:
        bundles:
            main:
                outlet: manifest
                manifest: main.manifest.json
```

For a full multi-bundle example with CSS, vendor extraction, lazy bundles, SSR, and test coverage, see [examples/full-example/.mendelrc](../examples/full-example/.mendelrc).

## Base configuration (`base-config`)

The `base-config` section defines the default variation and build output directory.

- `id`: required identifier for the base variation, usually `base`.
- `dir`: required directory containing the default source tree. `dir` resolves against the working directory, so run Mendel from `projectRoot`.
- `outdir`: output directory for generated bundles, manifests, and SSR files. `outdir` defaults to the current working directory, so set it explicitly.

## Variations and fallback chains (`variation-config`)

The `variation-config` section declares where variation folders live and how each variation falls back through other folders to `base`.

- `variation-dirs`: array of root directories containing variation folders, relative to `projectRoot`. Keep variation folder names unique across all listed roots.
- `variations`: map of variation ID to an optional ordered list of fallback folder names.

For each variation ID, Mendel builds the chain `[<variationId>, ...listedFolders]`, filters out directories that do not exist on disk, and appends `base-config.dir` at the end.

- Declare each shared folder as its own entry above every variation that lists it.
- Fallback chains are not recursive. Listing another variation's folder adds only that folder, not that variation's own fallback list.
- Mendel ignores a declared variation whose resolved chain contains only `base` because neither its own folder nor any fallback folder exists.
- In production, Mendel searches the full chain of the variation declared first in `variations`, then the chain of the next one.

Because `.mendelrc` is YAML, standard YAML anchors such as `&variations` and `*variations` work when you want to place the variation list at the top of the file and reference it under `variation-config`.

## Transforms (`transforms`)

The `transforms` section maps arbitrary transform IDs to installed Mendel transform or parser plugins and their options.

```yaml
transforms:
    javascript-sources:
        plugin: mendel-transform-babel
        options:
            presets:
                - '@babel/preset-env'
                - '@babel/preset-react'
    inline-env:
        plugin: mendel-transform-inline-env
    minify:
        plugin: mendel-transform-uglify
    json-parser:
        plugin: mendel-parser-json
```

Each plugin runs in either `ist` mode for per-file Independent Source Transforms, which is the default, or `gst` mode for Graph Source Transforms over the resolved dependency graph.

Transforms must be deterministic. Each manifest entry records a SHA-1 of its transformed source, and those hashes feed the bundle URL, so a transform that embeds `Date.now()` or a random identifier changes every bundle URL on every deploy. Keep per-build and per-commit values out of module source and put them in the HTML response instead. If bundle URLs change between builds with no source edits, diff the manifest JSON to find the module whose `source` and `sha` changed.

Built-in transforms and parsers in this repository:

- `mendel-transform-babel`
- `mendel-transform-buble`
- `mendel-transform-inline-env`
- `mendel-transform-istanbul`
- `mendel-transform-less`
- `mendel-transform-uglify`
- `mendel-parser-json`
- `mendel-parser-plaintext`

## File types (`types`)

The `types` section assigns transforms and parsers by file pattern rather than by bundle, so Mendel transforms each source file once across all bundles that include it.

```yaml
types:
    json:
        extensions:
            - .json
        parser: json-parser
        parser-to-type: js
        include-node_modules: true
    js:
        glob:
            - '**/*.{js,jsx}'
        transforms:
            - javascript-sources
            - inline-env
    css:
        extensions:
            - .css
        resource: true
```

Supported type fields:

- `extensions` or `glob`: match files by extension or glob pattern, including `!` exclusions. Specify one; if both are set, `glob` wins.
- `transforms`: ordered list of transform IDs from `transforms`.
- `parser` and `parser-to-type`: run a parser transform that converts the file into another declared type, such as `json` to `js`, or `.md` to `js` via `mendel-parser-plaintext`. Circular type conversions are rejected.
- `include-node_modules`: boolean, default `false`. Note the underscore in `node_modules`. Set `true` to apply this type's transforms to matching files inside `node_modules`, such as JSON parsing or production minification.
- `resource`: boolean, default `false`. Marks non-JS resource types such as CSS so executable module walks exclude them.
- `binary`: boolean, default `false`. Reads files as raw binary data instead of UTF-8 text.

## Generators and post-generators (`generators`, `postgenerators`)

Generators are optional plugins that customize which entries belong to each bundle for code splitting and vendor extraction. Bundles without a `generator` use Mendel's built-in default dependency walker.

```yaml
generators:
    - id: extract-bundles
      plugin: mendel-generator-extract
    - id: node-modules-generator
      plugin: mendel-generator-node-modules
```

Mendel executes generators sequentially in declaration order:

- `mendel-generator-extract` extracts entry subgraphs declared in a child bundle out of its `from` parent bundle for lazy-loaded bundles.
- `mendel-generator-node-modules` moves `node_modules` dependencies from the listed `from` bundles, or from `all`, into a dedicated vendor bundle.
- `mendel-generator-prune` runs under `postgenerators` with a `groups` list of bundle ID arrays to strip dangling cross-bundle dependencies and remap exposed IDs.

An empty generated bundle fails the build rather than emitting an empty output file.

## Outlets (`outlets`)

Outlets convert a generated bundle into browser JS, CSS, production manifests, or SSR files.

```yaml
outlets:
    - id: javascript-bundle
      plugin: mendel-outlet-browser-pack
    - id: manifest
      plugin: mendel-outlet-manifest
      options:
          envify: false
          uglify: false
    - id: css
      plugin: mendel-outlet-css
      options:
          plugin:
              - autoprefixer
    - id: ssr
      plugin: mendel-outlet-server-side-render
      options:
          dir: server
          requireTransform: true
          includeNodeModules: false
```

Built-in outlets:

- `mendel-outlet-browser-pack`: emits browser-ready CommonJS bundles with `browser-pack`, injecting `global` and `process` shims when needed. It adds an inline source map and `mendel://<project>/<path>` script identity to each module that has a source map. Use the manifest outlet in production, because these maps contain variation paths.
- `mendel-outlet-css`: concatenates variation-resolved CSS entries in order and runs optional PostCSS plugins declared under `options.plugin`.
- `mendel-outlet-manifest`: writes JSON manifests consumed by `mendel-core` and `mendel-middleware` in production. Defaults to `envify: true` and `uglify: true` unless overridden in outlet or bundle options.
- `mendel-outlet-server-side-render`: writes a server manifest plus per-file transformed Node modules under `<outdir>/<options.dir>` for production SSR via `mendel-loader`. Forces `runtime: main`. Set `requireTransform: true` for variation-aware relative `require()` calls. Configure one SSR outlet bundle per project. In production, Node must recognize the extension of every relative module that SSR loads. If any of them use `.jsx`, register the extension at server startup with `require.extensions['.jsx'] = require.extensions['.js']`.

## Bundles (`bundles`)

The `bundles` section defines each output bundle, its entry points, its outlet, and optional generator wiring.

```yaml
bundles:
    main:
        outlet: javascript-bundle
        outfile: main.js
        entries:
            - ./main.jsx
    vendor:
        outlet: javascript-bundle
        outfile: vendor.js
        generator: node-modules-generator
        from:
            - main
            - lazy
    lazy:
        outlet: javascript-bundle
        outfile: lazy.js
        generator: extract-bundles
        from: main
        entries:
            - ./components/lazy.jsx
    css:
        outlet: css
        outfile: main.css
        entries:
            - ./css/index.css
            - '!css/reset.css'
```

Common bundle options:

- `outlet`: outlet ID from `outlets`.
- `entries`: array of entry paths or globs, including `!` exclusions.
- `outfile`: output file path resolved relative to `base-config.outdir`.
- `manifest`: manifest JSON path resolved relative to `base-config.outdir`, used by manifest and SSR outlets.
- `generator` and `from`: optional generator ID and source bundle ID, array of IDs, or `all`.
- `runtime`: target dependency runtime, `browser` or `main`.
- `serveAs`: set `css` on a production manifest bundle so `mendel-middleware` serves it as `text/css`.
- `envify` and `uglify`: per-bundle overrides for `mendel-outlet-manifest` and `mendel-outlet-server-side-render`.

## Environment overrides (`env`)

Every top-level key can be overridden per environment under `env.<name>`.

In production, switch every client JS and CSS bundle to the `manifest` outlet and assign each one a `manifest` filename. Keep the SSR bundle on the `ssr` outlet.

```yaml
env:
    production:
        types:
            js:
                include-node_modules: true
                transforms:
                    - javascript-sources
                    - inline-env
                    - minify
        bundles:
            main:
                outlet: manifest
                manifest: main.manifest.json
            css:
                outlet: manifest
                manifest: css.manifest.json
                serveAs: css
                envify: false
                uglify: false
            server:
                outlet: ssr
                manifest: ssr.manifest.json
                entries:
                    - ./main.jsx
                runtime: main
```

## Routes, shims, IPC, and ignores

### `route-config`

`route-config` sets the Express routes registered by `mendel-development-middleware` and `mendel-middleware`:

```yaml
route-config:
    variation: /mendel/:variations/:bundle
    hash: /mendel/:hash/:bundle
```

The defaults omit a `.js` suffix. Override `hash` to `/mendel/:hash/:bundle.js` if your CDN or routing rules expect file extensions.

### `cache-connection`

`cache-connection` configures the Unix socket connecting the `mendel --watch` daemon and its clients:

```yaml
cache-connection:
    type: unix
```

Only `type: unix` is supported. The socket path defaults to `MENDEL_IPC`, or `.mendelipc` when `MENDEL_IPC` is unset. `MENDEL_IPC` applies only when `path` is not set in `cache-connection`, so omit `path` when running multiple daemons or isolating tests with `MENDEL_IPC`.

### `shim`

Mendel supplies browser Node core shims from `node-stdlib-browser` plus a `global` shim by default. Override individual Node core modules per project under `shim`:

```yaml
shim:
    fs: false
    crypto: ./src/shims/crypto.js
```

### `ignores` and `support`

- `ignores`: glob patterns excluded from file watching and the cache. Dot-directories inside `projectRoot` are always ignored.
- `support`: extra file or directory paths watched alongside `base-config.dir` and `variation-dirs`.
