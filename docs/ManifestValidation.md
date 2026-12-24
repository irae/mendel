# Manifest identity and deterministic transforms

Production manifests index modules by normalized logical path and hash each module's transformed source. Two rules keep those manifests predictable and CDN caches stable across deploys.

## Module identity and normalized paths

Mendel identifies every module by its logical path without its file extension or a trailing `/index`.

```text
.
├── base
│   ├── body.js
│   └── square.js
└── variations
    └── blue_square
        └── square.js
```

Under this rule, `square.js`, `square.jsx`, and `square/index.js` all share the same normalized ID, `./square`.

- Across different variation folders, matching normalized IDs form overrides of the same logical module.
- Inside a single variation folder, keep only one file for a given normalized ID. If a folder contains both `square.js` and `square/index.js`, the manifest keeps the first entry and drops the other without an error.

## Deterministic transforms

Each module entry in a manifest records a SHA-1 hash of its transformed source. At request time, `mendel-core` combines the SHA-1 hashes of every resolved module into the bundle's content-addressed URL.

A transform must return identical output for identical input. If a transform embeds changing values such as `Date.now()` or random identifiers, every build produces a new SHA for unchanged files and invalidates CDN URLs on every deploy.

```js
// Non-deterministic Mendel IST transform
module.exports = function timestampTransform({ source, map }) {
    return {
        source: `${source}\n// Generated: ${Date.now()}\n`,
        map,
    };
};
```

Keep values that change per build or per commit out of module source. Put them in the HTML response instead.

If bundle URLs change across consecutive builds with no source edits, diff the manifest JSON outputs to see which module's `source` and `sha` changed, then inspect the transforms configured for that file type.
