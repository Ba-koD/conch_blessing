// Run the shipped review script with instrumented canvas/GL calls. Geometry
// and palette inspection uses the software renderer in inspection.py.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.resolve(__dirname, '..');
const dir = path.join(root, 'docs/previews/aprilfools');
const rows = JSON.parse(fs.readFileSync(path.join(dir, 'items.json')));
const script = fs.readFileSync(path.join(dir, 'review.html'), 'utf8').split('<script>')[1].split('</script>')[0];

async function check() {
    let frame, draws = 0, viewports = 0, uploaded = 0, downloads = 0, uniformReads = 0;
    const gl = new Proxy({
        getShaderParameter: () => true, getProgramParameter: () => true,
        viewport() { viewports++; },
        drawElements(t, count) { assert(count > 0 && count % 3 === 0); draws++; },
        bufferData(target, data) { assert(data.length > 0); uploaded++; },
        getUniformLocation(p, key) { uniformReads++; return key; }
    }, {get: (obj, k) => obj[k] ?? (() => ({}))});
    const nodes = {};
    for (const id of ['view','name','stats','select','original','still','spin','pause','front','download','error']) {
        nodes[id] = { textContent:'', children:[], clientWidth:500, clientHeight:360,
            getContext: () => gl, setPointerCapture() {}, append(o) { this.children.push(o); },
            style: { setProperty(k,v) { this[k]=v; } } };
    }
    const ctx = vm.createContext({
        document: { getElementById: id => nodes[id], createElement: () => ({click() {downloads++;}}) },
        atob, Blob, TextDecoder, DecompressionStream, Response, URL, devicePixelRatio:1,
        Option: class { constructor(name,value) { this.value=value; } },
        requestAnimationFrame: cb => { frame=cb; }, setTimeout: cb => cb(),
        location:{hash:'#landmine'}
    });
    await vm.runInContext(script,ctx);
    assert.equal(nodes.error.textContent,'');
    assert.equal(nodes.name.textContent,'landmine');
    assert.equal(nodes.select.children.length,rows.length);
    frame(20);
    nodes.pause.onclick();
    const frozen = draws;
    frame(40);frame(60);
    assert.equal(draws,frozen);
    assert.equal(viewports,1);
    nodes.view.onpointerdown({clientX:0,clientY:0});
    nodes.view.onpointermove({clientX:182,clientY:10});
    nodes.view.onpointerup();
    frame(80);
    assert(draws > frozen);
    assert.notEqual(nodes.spin.style.backgroundPosition,'0px 0');
    nodes.front.onclick();frame(100);
    assert.equal(nodes.spin.style.backgroundPosition,'0px 0');
    nodes.view.clientWidth=250;
    frame(120);
    assert.equal(viewports,2);
    for (const r of rows) {
        nodes.select.value=r.key;
        nodes.select.onchange();
        const before=draws;
        frame(140);
        assert(draws>before);
        assert.equal(nodes.name.textContent,r.key);
        const entry=vm.runInContext('data[$("select").value]',ctx);
        for (const k of ['original','still','spin','glb']) {
            const file=k==='glb' ? path.join(dir,'models',r.key+'.glb')
                : path.join(root,'resources',k==='original'?r.source:r[k]);
            assert(Buffer.from(entry[k],'base64').equals(fs.readFileSync(file)),r.key+' '+k);
        }
    }
    nodes.download.onclick();
    assert.equal(downloads,1);
    assert.equal(uniformReads,7);
    assert.equal(viewports,2);
    nodes.pause.onclick();frame(240);
    assert.notEqual(nodes.spin.style.backgroundPosition,'0px 0');
    console.log('PASS',rows.length,'model selections, buffers',uploaded,'pause/drag/front/resize/download and embedded bytes');
}
check().catch(e => { console.error(e); process.exitCode=1; });
