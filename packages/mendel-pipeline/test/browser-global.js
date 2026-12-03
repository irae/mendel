const tap = require('tap');
const fs = require('fs');
const os = require('os');
const path = require('path');
const vm = require('vm');
const { createHash } = require('crypto');
const { Writable } = require('stream');
const MendelMiddleware = require('../../mendel-middleware');
const { baseYaml, runBuild } = require('./helpers');

function fetchBundle(handle, url) {
    return new Promise((resolve, reject) => {
        let source = '';
        const res = new Writable({
            write(chunk, encoding, callback) {
                source += chunk.toString();
                callback();
            },
        });
        res.set = () => {};
        res.once('finish', () => resolve(source));
        res.once('error', reject);
        handle({ url }, res, () => reject(new Error(`Unhandled URL: ${url}`)));
    });
}

tap.test(
    'production vendor bundles provide a browser global without leaking it',
    async (t) => {
        const root = fs.mkdtempSync(
            path.join(os.tmpdir(), 'mendel-browser-global-')
        );
        t.teardown(() => fs.rmSync(root, { recursive: true, force: true }));
        fs.mkdirSync(path.join(root, 'app'));
        fs.mkdirSync(path.join(root, 'build'));
        fs.mkdirSync(path.join(root, 'node_modules', 'selection'), {
            recursive: true,
        });
        fs.writeFileSync(
            path.join(root, 'node_modules/selection/package.json'),
            JSON.stringify({ name: 'selection', main: 'index.js' })
        );
        fs.writeFileSync(
            path.join(root, 'node_modules/selection/index.js'),
            '"use strict"; module.exports = global.getSelection();'
        );
        fs.writeFileSync(
            path.join(root, 'app/index.js'),
            `window.result = require('selection');
function readLocal(global) { return global.getSelection(); }
window.localResult = readLocal({ getSelection: () => 'local' });
window.globalType = typeof global;`
        );

        const generator = path.resolve(
            __dirname,
            '../../mendel-generator-node-modules'
        );
        const yaml =
            baseYaml({
                entry: 'index.js',
                extraTop: `environment: production

generators:
  - id: vendor
    plugin: ${generator}
`,
                types: '    include-node_modules: true',
            }) +
            `  vendor:
    outlet: manifest
    manifest: vendor.manifest.json
    generator: vendor
`;
        await new Promise((resolve, reject) => {
            runBuild(root, yaml, (error) =>
                error ? reject(error) : resolve()
            );
        });

        const req = { url: '/' };
        const handle = MendelMiddleware({ projectRoot: root });
        handle(req, {}, () => {});
        req.mendel.setVariations([]);
        const vendorUrl = req.mendel.getURL('vendor');
        const vendor = await fetchBundle(handle, vendorUrl);
        const main = await fetchBundle(handle, req.mendel.getURL('main'));

        const browser = vm.createContext({ getSelection: () => 'selected' });
        browser.window = browser;
        vm.runInContext(vendor, browser);
        vm.runInContext(main, browser);
        t.equal(
            browser.result,
            'selected',
            'a dependency in the separate vendor bundle sees window'
        );
        t.notOk(
            Object.hasOwn(browser, 'global'),
            'does not create window.global'
        );
        t.equal(browser.localResult, 'local', 'local bindings still work');
        t.equal(
            browser.globalType,
            'undefined',
            'a local binding does not trigger the wrapper in the main bundle'
        );

        const manifestPath = path.join(root, 'build/vendor.manifest.json');
        const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
        for (const row of manifest.bundles) {
            for (const data of row.data) {
                data.sha = createHash('sha1').update(data.source).digest('hex');
                delete data.needsBrowserGlobal;
            }
        }
        fs.writeFileSync(manifestPath, JSON.stringify(manifest));
        delete require.cache[manifestPath];
        const oldReq = { url: '/' };
        const oldHandle = MendelMiddleware({ projectRoot: root });
        oldHandle(oldReq, {}, () => {});
        oldReq.mendel.setVariations([]);
        t.not(
            vendorUrl,
            oldReq.mendel.getURL('vendor'),
            'an updated bundle has a new cache URL'
        );
        t.equal(
            req.mendel.getURL('main'),
            oldReq.mendel.getURL('main'),
            'unaffected cache URL stays the same'
        );
    }
);
