# PlanOut assignment example (legacy)

> **Legacy example.** This example uses Mendel's legacy v1 `.mendelrc` configuration format and does not run on Mendel v4. It remains in the repository as a reference for integrating [PlanOut](https://facebookarchive.github.io/planout/) assignment logic with Mendel. For a runnable Mendel v4 application, see [examples/full-example](../full-example).

This example uses [PlanOut.js](https://github.com/HubSpot/PlanOut.js), a JavaScript implementation of PlanOut, to assign visitors across two independent experiment layers.

`layer_1` contains two variations plus `base`, and `layer_2` contains three variations plus `base`:

```text
├── base
│   ├── components
│   │   ├── app.js
│   │   ├── body.js
│   │   ├── docs.js
│   │   ├── footer.js
│   │   └── header.js
│   └── main.js
└── variations
    ├── layer_1_bucket_A
    │   └── components
    │       └── body.js
    ├── layer_1_bucket_B
    │   └── components
    │       └── body.js
    ├── layer_2_bucket_A
    │   └── components
    │       ├── footer.js
    │       └── header.js
    ├── layer_2_bucket_B
    │   └── components
    │       ├── footer.js
    │       └── header.js
    └── layer_2_bucket_C
        └── components
            ├── footer.js
            └── header.js
```

`PlanoutAssignment.js` implements a uniform PlanOut experiment across both layers. PlanOut hashes each parameter name (`layer_1` or `layer_2`) together with the visitor's cookie UUID so assignments stay deterministic per visitor and uncorrelated across layers.

PlanOut also emits exposure log events containing the experiment name, salt, inputs, and assigned parameters so your analytics pipeline can correlate outcomes with assignments.

The two layers produce 12 valid combinations:

- `base`
- `layer_1_bucket_A`
- `layer_1_bucket_B`
- `layer_2_bucket_A`
- `layer_2_bucket_B`
- `layer_2_bucket_C`
- `layer_1_bucket_A`, `layer_2_bucket_A`
- `layer_1_bucket_A`, `layer_2_bucket_B`
- `layer_1_bucket_A`, `layer_2_bucket_C`
- `layer_1_bucket_B`, `layer_2_bucket_A`
- `layer_1_bucket_B`, `layer_2_bucket_B`
- `layer_1_bucket_B`, `layer_2_bucket_C`
