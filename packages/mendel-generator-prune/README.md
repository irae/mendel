# mendel-generator-prune

Post-generator that removes dangling dependency references from bundles, such as requires of modules that a transform like `mendel-transform-inline-env` eliminated. It also assigns stable normalized IDs (`expose`) to modules shared across bundle groups so updating one bundle does not break cross-bundle requires from another.

Configure under `postgenerators` in `.mendelrc`. See [docs/Configuration.md](../../docs/Configuration.md).
