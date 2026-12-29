# mendel-core

`mendel-core` is the production manifest resolver behind `mendel-middleware`. It loads pre-built [Mendel manifests](../../docs/Design.md) into memory at server startup and resolves any combination of active variations synchronously with no disk or network I/O.

It supports a two-step resolution flow:

1. Given an array of active variation IDs, `mendel-core` resolves the matching dependency tree and computes a deterministic content-addressed hash.
2. Given a hash from step 1, `mendel-core` reconstructs and validates the exact same dependency list from the in-memory manifest.

## Hash format (v2)

Each Mendel hash is a URL-safe Base64 string (RFC 4648 section 5) encoding six fields:

1. **ID**: the 6-byte ASCII string `"mendel"`.
2. **Version**: `uint8(2)`.
3. **Variation indices**: for each walked module with more than one variation entry, `uint8(index)` for values `0` to `253`, or `uint8(254)` followed by `uint16(index)` for values up to `65535`.
4. **Delimiter**: `uint8(255)` marking the end of the variation index array.
5. **File count**: `uint16` count of walked modules.
6. **Content hash**: 20-byte SHA-1 digest over the concatenated module SHA-1 hashes in walk order.

The hash contains no variation names, file paths, cookies, or user identifiers. CDNs can cache responses globally with no `Vary` header.

## Reference usage

Most applications use [mendel-middleware](../mendel-middleware) instead of calling `mendel-core` directly. See [examples/full-example](../../examples/full-example/) for a complete server setup.

To call `mendel-core` directly:

```js
const MendelTrees = require('mendel-core');
const trees = new MendelTrees();

const { lookupChains } = trees.variationsAndChains(['admin', 'acme']);
const tree = trees.findTreeForVariations('main', lookupChains);
// tree.hash -> content-addressed hash for the bundle URL
// tree.deps -> resolved module records

const resolved = trees.findTreeForHash('main', tree.hash);
// resolved.deps -> validated module records ready to pack
```

For development serving with incremental rebuilds, see [mendel-development-middleware](../mendel-development-middleware).
