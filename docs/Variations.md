# Working with variations

This guide covers how to create, organize, review, promote, and remove Mendel variations in day-to-day engineering work. For architectural rationale and runtime internals, see [Design.md](Design.md). For `.mendelrc` syntax, see [Configuration.md](Configuration.md).

## Mental model

A variation is a sparse replacement tree, not a git branch and not a patch applied to `base`.

- Your `base-config.dir` directory holds the default client and SSR source tree.
- Each variation directory under `variation-config.variation-dirs` mirrors logical paths from `base` and contains only files that differ.
- A matching file replaces the whole module. Any missing file falls through to the next configured folder, and finally to `base`.
- Declaring a variation in `.mendelrc` registers its folder and fallback chain. Declaration alone does not enable the variation for any user.
- Application middleware selects active variations per request. Mendel resolves those selections into browser bundles, CSS bundles, and SSR modules.

### Fallback chains are not recursive

In `.mendelrc`, each variation lists the ordered folders it falls back through before `base`:

```yaml
variation-config:
    variation-dirs:
        - ./src/client/variations
    variations:
        brand_shared:
        brand_dark:
        partner_alpha:
            - brand_dark
            - brand_shared
```

For `partner_alpha`, Mendel looks up every logical module in `partner_alpha`, then `brand_dark`, then `brand_shared`, then `base`.

Declare each shared folder as its own entry above every variation that lists it.

Listing another variation in a chain adds only that folder. It does not pull in that folder's own configured chain. If `brand_dark` had its own fallback list, `partner_alpha` would not inherit that list automatically. Keep shared layers explicit in every variation that depends on them.

### Module resolution rules

Imports and `require()` calls resolve inside the selected variation chain:

- A file in `base` must require a path that resolves in `base`. A variation can replace that dependency at the same logical path without copying the base parent.
- A file in a variation can require a file from its own folder, from any folder in its configured chain, or from `base`. A variation-only helper needs no base counterpart as long as a bundle entry reaches it.
- Always require logical module paths rather than physical variation paths such as `require('../../variations/my_feature/widget')`. Mendel normalizes physical paths to their logical path, so they do not pin a specific variation.
- Mendel identifies modules by logical path without the file extension or a trailing `/index`. `widget.js`, `widget.jsx`, and `widget/index.js` all share the normalized ID `./widget`. Keep only one of them in any single variation folder. See [ManifestValidation.md](ManifestValidation.md).

### Multiple active variations and priority

A single request can activate multiple variations, such as a white-label site variation plus a gated feature variation or a rollout variation. In production, Mendel searches the full chain of the variation declared first in `.mendelrc`, then the chain of the next one.

Inspect overlapping modules and verify intended combinations instead of reordering `.mendelrc` to work around one conflict.

### Keeping replacements current with base

Changes to a file in `base` do not automatically flow into existing variation copies of that file.

- When editing a `base` file that also exists in one or more variations, check those variations and port any bug fixes or contract changes they need.
- When updating an existing variation, diff its file against the current effective fallback in the chain so you keep recent fixes instead of overwriting them with stale code.

## Choosing the replacement boundary

Small, well-chosen replacement boundaries keep variations cheap to maintain and easy to delete or promote.

1. Read the current effective implementation and check for existing extension points.
2. Replace an existing small module when your change matches its boundary.
3. For an additive feature inside a large parent component, use a stub module instead of copying the parent.
4. Copy and replace a larger module only when you are changing that module's behavior rather than inserting one child.

### The stub module pattern

When a variation needs to add a button, panel, banner, or section inside a large component, duplicating the entire parent leaves a second copy to update whenever the parent changes.

Instead, add a small stub module in `base` at the insertion point:

```jsx
// src/client/base/components/project-header/extra-action.jsx
module.exports = function ExtraAction() {
    return null;
};
```

Render `<ExtraAction />` from the base parent, then put the real implementation at the same logical path in the variation:

```jsx
// src/client/variations/project_sharing/components/project-header/extra-action.jsx
const React = require('react');

module.exports = function ExtraAction({ projectId }) {
    return <button onClick={() => openShareModal(projectId)}>Share</button>;
};
```

Keep the stub minimal and put supporting modules inside the variation folder so none of the feature code ships in `base`. For a directly rendered React component, export a function that returns `null` rather than exporting `null` directly. Give stub modules neutral names because `base` retains the `require()` path literal.

The same pattern keeps shared routers out of variations. Have `base/router.jsx` spread a stub module such as `base/router-admin-link.js` that exports `[]`, then replace `router-admin-link.js` in the variation to require and register the variation's views:

```js
// src/client/base/router-admin-link.js
module.exports = [];
```

```js
// src/client/variations/admin/router-admin-link.js
const AdminPanel = require('./views/admin-panel');
const AdminUsers = require('./views/admin-users');

module.exports = [
    { path: '/admin', component: AdminPanel },
    { path: '/admin/users', component: AdminUsers },
];
```

`router.jsx` stays untouched in `base`, and users without the variation never download the admin views.

## Common variation patterns

One mechanism supports several distinct product workflows.

### Gated features

Use a variation for role-restricted or paid-tier interfaces. Application middleware checks the authenticated user's role or entitlement on the server and adds the variation name only for eligible requests.

In production, Mendel builds a separate content-addressed bundle for that variation. Other users do not receive the feature code, and neither bundle URLs nor compiled bundles contain variation names. Give stub modules neutral names so their path literals do not reveal gated feature names in `base`.

### White-label sites

Use a shared layer for common custom-domain behavior, plus optional shared layers for themes or regional notices. Each white-label site variation folder then overrides only what differs for that site, such as a header, a footer, and a stylesheet.

```yaml
variations:
    custom_domain:
    theme_dark:
    regional_notice:
    acme_corp:
        - theme_dark
        - custom_domain
    globex_eu:
        - regional_notice
        - custom_domain
```

To preview a visual refresh of an existing white-label site before launch, declare a second variation such as `globex_refresh` above `globex_eu` in `.mendelrc` with no fallback chain of its own. Activate both together during preview. Because `globex_refresh` sits earlier in `.mendelrc`, its files override `globex_eu`, while untouched files fall through to `globex_eu`, `regional_notice`, and `custom_domain`.

### Feature rollouts and toggles

Build a new feature in its own variation directory and register it in `.mendelrc`. Preview it locally or in staging via request parameters, enable it for internal accounts or selected tenants first, then expand it by allowlist or percentage in application middleware.

Because the variation is isolated from `base`, shipping an unfinished or partially rolled-out feature adds zero bytes and zero runtime branches to users outside the rollout.

### A/B testing at scale

Short, isolated experiments work anywhere. Long-running experiments with year-long holdbacks, also called back-buckets, and large codebases running many concurrent experiments accumulate scattered conditionals and dead code under flag-based tools.

Assign users with your external assignment tool, pass the resulting variation IDs to `req.mendel.setVariations()`, and let Mendel compose the matching client and SSR bundles per request from the pre-built manifest.

## CSS, JSON, and server-side code

- **CSS and Less.** Styles participate in the same fallback tree as JavaScript. A variation can override a `theme.css` or component stylesheet at the same logical path. When editing shared CSS classes outside a variation, check consumers across other variations that rely on those selectors.
- **JSON and plaintext.** Configuration files, copy maps, and Markdown or template files configured with `mendel-parser-json` or `mendel-parser-plaintext` resolve through the same variation chain.
- **Server-side rendering and templates.** Modules included in the `mendel-outlet-server-side-render` bundle resolve through the same variation selection on the server. That covers both React SSR entry points and other server-rendered modules such as variation-specific email templates.
- **Server-only logic and authorization.** Mendel overlays client and isomorphic modules, not general backend routes or database handlers. Gate server endpoints explicitly in ordinary server code, and always enforce permissions independently of UI visibility or client query parameters.

## Reviewing and diffing variations

Because variations are plain directories, standard diff tools work without parsers or plugins.

Compare a variation directly against `base`:

```bash
diff -ru src/client/base/components/header.jsx src/client/variations/partner_acme/components/header.jsx
```

During code review on a branch, split the diff so reviewers inspect variation files separately from shared `base`, `.mendelrc`, and server changes:

```bash
# Only files inside variations/
git diff "$(git merge-base main HEAD)" -- ':(top,glob)src/client/variations/**'

# Everything outside variations/ (.mendelrc, base stubs, server gates, assets)
git diff "$(git merge-base main HEAD)" -- . ':(top,exclude,glob)src/client/variations/**'
```

On every variation review, verify:

- Every replaced file has a tight boundary and preserves recent fixes from its effective fallback.
- Shared `base` changes are minimal stub modules or deliberate shared improvements.
- `.mendelrc` declaration, variation files, fallback chain, and server activation logic agree.
- Both variation-off and variation-on paths work in client rendering and SSR.

## Variation lifecycle

### Promoting a variation into base

When a feature variation becomes the default experience:

1. Diff every file in the variation against `base` to preserve any unrelated `base` updates that landed after the variation was created.
2. Move each variation file into `base` at the same logical path.
3. Collapse any stub modules that are no longer needed if the implementation belongs inline.
4. Remove the variation directory and its `.mendelrc` entry, plus any references to it in other variations' fallback chains.
5. Remove any middleware selection code or server gates that referenced the variation name.

### Deleting a variation

When an experiment ends, a feature is dropped, or a white-label site retires:

1. Check `.mendelrc` to confirm no other variation lists it in its fallback chain.
2. Delete the variation directory.
3. Remove the entry from `.mendelrc`.
4. Remove any middleware rules, server gates, or static assets belonging exclusively to that variation.
5. Remove any stub module in `base` that only this variation implemented.

Neither promotion nor deletion leaves behind dead conditional branches in shared application files.
