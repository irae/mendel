# mendel-generator-prune

Post-generator that removes dangling entries from bundles, such as modules initially required and later eliminated by a transform like `mendel-transform-inline-env`. It also assigns stable normalized IDs (`expose`) to modules shared across bundle groups so updating one bundle does not break cross-bundle requires from another.

Configure under `postgenerators` in `.mendelrc`. See [docs/Configuration.md](../../docs/Configuration.md).
