# mendel-deps

Extracts dependency literals from source files for the Mendel build pipeline. Parses JavaScript, JSX, `.cjs`, and `.mjs` files via `@babel/parser` and `@babel/traverse` for `require()` and `import` statements, and parses CSS files via PostCSS for `@import` rules.

See [docs/agents/dual-package-cjs.md](../../docs/agents/dual-package-cjs.md) and [docs/agents/architecture.md](../../docs/agents/architecture.md).
