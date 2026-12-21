// Runs the HTML5 build in headless Edge or Chrome, unattended. The pretend server must run (test_server/pretend_sentry.py).
//     node tools/web/run_web.mjs <folder with index.html> <new output folder> [autotest|mouse]
// autotest: the self-test. After each error it makes on purpose, the page is loaded again, like a player would.
// mouse: clicks every button of the demo with a real mouse, on a desktop and on a phone's screen, and takes pictures.
import { spawn, spawnSync } from 'node:child_process';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const [site, out, mode = 'autotest'] = process.argv.slice(2);
const edgePath = process.env.BROWSER_EXE || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
fs.mkdirSync(out, { recursive: true });
const types = { '.html': 'text/html', '.js': 'application/javascript', '.png': 'image/png', '.json': 'application/json', '.css': 'text/css', '.wasm': 'application/wasm' };
const server = http.createServer((q, a) => {
    const f = path.join(site, decodeURIComponent(q.url.split('?')[0]).replace(/\.\./g, '').replace(/\/$/, '/index.html'));
    if (!fs.existsSync(f) || fs.statSync(f).isDirectory()) { a.writeHead(404); a.end(); return; }
    a.writeHead(200, { 'Content-Type': types[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
    fs.createReadStream(f).pipe(a);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const url = `http://127.0.0.1:${server.address().port}/index.html`, port = 20000 + Math.floor(Math.random() * 20000), profile = path.join(out, 'profile');
const edge = spawn(edgePath, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${path.resolve(profile)}`, '--no-first-run', '--use-angle=swiftshader',
    '--enable-unsafe-swiftshader', '--mute-audio', '--window-size=1280,720', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let result = 1;
try {
    let target;
    for (let i = 0; i < 150 && !target; i++) { await sleep(200); try { target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page'); } catch { } }
    const ws = new WebSocket(target.webSocketDebuggerUrl);
    await new Promise((r) => ws.addEventListener('open', r));
    let id = 0; const pending = new Map(), logs = [];
    const say = (t) => { logs.push(t); fs.appendFileSync(path.join(out, 'console.txt'), t + '\n'); };
    const send = (method, params = {}) => new Promise((r) => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
    ws.addEventListener('message', (m) => {
        const g = JSON.parse(m.data);
        if (g.id && pending.has(g.id)) { pending.get(g.id)(g); pending.delete(g.id); }
        if (g.method === 'Runtime.consoleAPICalled') say(g.params.args.map((a) => a.value ?? a.description ?? '').join(' '));
        if (g.method === 'Page.javascriptDialogOpening') { say('[dialog] ' + g.params.message); send('Page.handleJavaScriptDialog', { accept: true }); }
        if (g.method === 'Runtime.exceptionThrown') say('[exception] ' + (g.params.exceptionDetails.exception?.description || g.params.exceptionDetails.text));
    });
    await send('Runtime.enable'); await send('Page.enable');
    const shot = async (name) => { const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(path.join(out, name + '.png'), Buffer.from(r.result.data, 'base64')); };
    const until = async (text, ms, from = 0) => { for (const e = Date.now() + ms; Date.now() < e; await sleep(100)) { const i = logs.findIndex((l, n) => n >= from && l.includes(text)); if (i >= 0) return i; } return -1; };
    if (mode === 'autotest') {
        await send('Page.navigate', { url: url + '?autotest=1' });
        let at = 0;
        for (let turn = 0; turn < 8; turn++) {
            const end = Date.now() + 240000; let what = '';
            while (Date.now() < end && !what) {
                await sleep(200);
                for (; at < logs.length && !what; at++) if (logs[at].includes('CRASH NOW')) what = 'crash'; else if (logs[at].includes('RESULT=')) { what = 'end'; result = logs[at].includes('PASS') ? 0 : 1; }
            }
            if (what !== 'crash') { if (!what) say('TIMEOUT'); break; }
            await sleep(3000);
            await send('Page.reload');
        }
        await shot('end');
        console.log(logs.filter((l) => /autotest\]|\[exception\]|\[dialog\]|TIMEOUT|GMSentry\]/.test(l)).map((l) => l.replace('[GMSentry autotest] ', '')).filter((l) => !l.startsWith('step ')).join('\n'));
    } else {
        for (const [name, w, h, phone] of [['desktop', 1280, 720, false], ['phone', 390, 844, true]]) {
            await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: phone ? 2 : 1, mobile: phone });
            if (phone) { await send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 }); }
            let from = logs.length;
            const open = async () => { from = logs.length; await send('Page.navigate', { url: url + '?rects=1' }); if (await until('BUTTONS ready', 30000, from) < 0) say('TIMEOUT'); await send('Runtime.evaluate', { expression: "document.documentElement.style.overflow = 'hidden'" }); await sleep(800); };
            await open();
            const rects = logs.slice(from).filter((l) => l.startsWith('BUTTON ')).map((l) => l.slice(7).split('|'));
            await shot(name + '_start');
            const press = async (r) => {
                const x = +r[1], y = +r[2];
                if (phone) { await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] }); await sleep(150); await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); }
                else { await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y }); await sleep(60); for (const type of ['mousePressed', 'mouseReleased']) { await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); await sleep(120); } }
                await sleep(700);
            };
            for (const r of rects) {
                const n = logs.length;
                await press(r);
                if (r[0] === 'Switch off') await press(r);  // and on again
                if (r[0] === 'Send now') await shot(name);
                const answer = logs.slice(n).filter((l) => /demo\]|exception|dialog/.test(l)).join(' ; ').slice(0, 300);
                console.log(`${name}: ${r[0]} -> ${answer || 'NOTHING HAPPENED'}`);
                if (r[0].startsWith('Crash')) { await sleep(1500); await open(); }
            }
            await sleep(2500);
        }
        result = 0;
    }
    ws.close();
} finally {
    // only what this script started
    if (process.platform === 'win32') spawnSync('taskkill', ['/T', '/F', '/PID', String(edge.pid)]); else edge.kill();
    server.close();
    await sleep(800);
    fs.rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 });
}
process.exit(result);
