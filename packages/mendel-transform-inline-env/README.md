# mendel-transform-inline-env

Mendel IST transform plugin that replaces `process.env.<NAME>` member reads with their build-time string values (or `undefined` when unset) so subsequent minification can strip dead branches, while leaving inherited `process.env` method calls intact as runtime reads.

Configure under `transforms` in `.mendelrc`. See [docs/Configuration.md](../../docs/Configuration.md).
