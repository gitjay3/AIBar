import fs from 'node:fs';
import vm from 'node:vm';

export function loadTestModel(filename) {
    const model = vm.createContext({qsTr: text => text});
    // Qt strings substitute the lowest numbered placeholder on each arg() call.
    vm.runInContext(`
        String.prototype.arg = function (value) {
            const placeholders = /%([1-9][0-9]?)/g;
            const first = Math.min(...Array.from(this.matchAll(placeholders), match => Number(match[1])));
            return this.replace(placeholders, (placeholder, index) =>
                Number(index) === first ? String(value) : placeholder);
        };
    `, model);
    vm.runInContext(fs.readFileSync(new URL(filename, import.meta.url), 'utf8'), model);
    return model;
}
