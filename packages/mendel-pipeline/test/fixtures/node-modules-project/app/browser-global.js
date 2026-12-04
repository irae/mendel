window.result = require('fake-selection');

function readLocal(global) {
    return global.getSelection();
}

window.localResult = readLocal({ getSelection: () => 'local' });
window.globalType = typeof global;
