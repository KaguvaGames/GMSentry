// GMSentry in browsers: sends the reports, catches JavaScript errors, and says goodbye when the page closes. The rest is GML.
var GMSentry_web = (function () {
    'use strict';
    var on = false, seen = null, reports = [], answers = {}, count = 0, goodbye = null, hooked = false, crumbs = [], scope = '';
    var fetch_ = window.fetch ? window.fetch.bind(window) : null;

    function bytes(base64) {
        var s = atob(base64), out = new Uint8Array(s.length);
        for (var i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
        return out;
    }
    // "at name (address:line:column)" of Chrome and Edge, "name@address:line:column" of Firefox and Safari
    function frames(stack) {
        var out = [], lines = String(stack || '').split('\n');
        for (var i = 0; i < lines.length && out.length < 60; i++) {
            var m = /^\s*at (?:(.+?) \()?(.*?):(\d+):(\d+)\)?\s*$/.exec(lines[i]) || /^(.*?)@(.*?):(\d+):(\d+)\s*$/.exec(lines[i]);
            if (!m) continue;
            out.unshift({ 'function': m[1] || '?', filename: m[2].split('?')[0], lineno: +m[3], colno: +m[4], in_app: true });
        }
        return out;
    }
    // an error of GML: the runner throws an object of its own with renamed fields, in this order: message, long message, script, line, stack
    function from_gml(error) {
        if (!error || typeof error !== 'object' || error instanceof Error) return null;
        var texts = [], lines = [];
        for (var k in error) {
            if (!Object.prototype.hasOwnProperty.call(error, k)) continue;
            if (typeof error[k] === 'string') texts.push(error[k]);
            else if (Array.isArray(error[k])) lines = error[k].map(String);
        }
        return texts.length ? { text: texts[0], long_text: texts[1] || '', lines: lines } : null;
    }
    function report(error, text, handled_by) {
        if (!on || reports.length >= 10) return;
        var gml = from_gml(error);
        if (gml) { reports.push(JSON.stringify({ gml: gml })); return; }
        var is = error instanceof Error, value = { type: is ? error.name : 'Error', value: String(is ? error.message : (text || error)),
            mechanism: { type: handled_by, handled: false } }, f = is ? frames(error.stack) : [];
        if (f.length) value.stacktrace = { frames: f };
        reports.push(JSON.stringify({ platform: 'javascript', level: 'error', timestamp: Date.now() / 1000, exception: { values: [value] },
            breadcrumbs: crumbs.map(function (b) { return { message: b }; }), extra: { gmsentry: scope } }));
    }
    function hook() {
        if (hooked) return;
        hooked = true;
        window.addEventListener('error', function (e) { if (e !== seen && (e.message || e.error)) report(e.error, e.message, 'onerror'); }, true);
        window.addEventListener('unhandledrejection', function (e) { report(e.reason, '', 'onunhandledrejection'); });
        window.addEventListener('pagehide', function () {
            if (!on || !goodbye || !fetch_) return;
            // the same way as all others, so a page that forbids beacons still works
            try { fetch_(goodbye.url, { method: 'POST', body: goodbye.text, keepalive: true, credentials: 'omit', referrerPolicy: 'no-referrer' }).catch(function () { }); } catch (x) { }
            goodbye = null;
        });
    }
    return {
        start: function () { on = true; hook(); return 0; },
        stop: function () { on = false; goodbye = null; reports = []; crumbs = []; scope = ''; return 0; },
        scope: function (json) { scope = json; return 0; },
        breadcrumb: function (json) { crumbs.push(json); if (crumbs.length > 100) crumbs.shift(); return 0; },
        clear: function () { crumbs = []; return 0; },
        next: function () {
            // GameMaker's own listener comes before ours, and asks from inside
            var e = window.event;
            if (!reports.length && e && e.type === 'error' && e !== seen && (e.message || e.error)) { seen = e; report(e.error, e.message, 'onerror'); }
            return reports.length ? reports.shift() : '';
        },
        crash: function () { setTimeout(function gmsentry_test() { throw new TypeError('GMSentry test error in JavaScript'); }, 0); return 0; },
        uuid: function () {
            var a = new Uint8Array(16), s = '';
            (window.crypto || window.msCrypto).getRandomValues(a);
            a[6] = (a[6] & 15) | 64; a[8] = (a[8] & 63) | 128;
            for (var i = 0; i < 16; i++) s += (a[i] < 16 ? '0' : '') + a[i].toString(16);
            return s;
        },
        send: function (url, base64, last) {
            if (!fetch_) return -1;
            var id = ++count, body = bytes(base64);
            answers[id] = '';
            // keepalive: goes on when the page closes. Browsers allow it for at most 64 KB in all
            fetch_(url, { method: 'POST', body: body, keepalive: !!last && body.length < 60000, credentials: 'omit', referrerPolicy: 'no-referrer' }).then(function (r) {
                answers[id] = r.status + '|' + (r.headers.get('X-Sentry-Rate-Limits') || '') + '|' + (r.headers.get('Retry-After') || '');
            }, function () { answers[id] = '0||'; });
            return id;
        },
        result: function (id) { var a = answers[id]; if (a === undefined) return '0||'; if (a) delete answers[id]; return a; },
        goodbye: function (url, text) { goodbye = text ? { url: url, text: text } : null; return 0; }
    };
})();
function __EXT_NATIVE____sentry_native_start(a, b) { return GMSentry_web.start(); }
function __EXT_NATIVE____sentry_native_stop() { return GMSentry_web.stop(); }
function __EXT_NATIVE____sentry_native_scope(a) { return GMSentry_web.scope(a); }
function __EXT_NATIVE____sentry_native_breadcrumb(a) { return GMSentry_web.breadcrumb(a); }
function __EXT_NATIVE____sentry_native_clear_breadcrumbs() { return GMSentry_web.clear(); }
function __EXT_NATIVE____sentry_native_beat() { return 0; }
function __EXT_NATIVE____sentry_native_next() { return GMSentry_web.next(); }
function __EXT_NATIVE____sentry_native_was_background(a) { return 0; }
function __EXT_NATIVE____sentry_native_crash(a) { return GMSentry_web.crash(); }
function __EXT_NATIVE____sentry_native_uuid() { return GMSentry_web.uuid(); }
function __EXT_NATIVE____sentry_native_info() { return 'browser'; }
function __EXT_NATIVE____sentry_web_send(a, b, c) { return GMSentry_web.send(a, b, c); }
function __EXT_NATIVE____sentry_web_result(a) { return GMSentry_web.result(a); }
function __EXT_NATIVE____sentry_web_goodbye(a, b) { return GMSentry_web.goodbye(a, b); }
function __EXT_NATIVE__GMSentry_invocation_handler() { return 0; }
function __EXT_NATIVE__GMSentry_queue_buffer() { return 0; }
