// The self-test. It needs test_server/pretend_sentry.py on this computer (http://127.0.0.1:18990). After the checks it crashes the game
// for real, once for every kind: whoever runs it (tools/) starts the game again until the log ends with RESULT=PASS or RESULT=FAIL.
#macro TEST_URL "http://127.0.0.1:18990"
#macro TEST_DSN "http://testkey@127.0.0.1:18990/42"
#macro TEST_DEAD "http://testkey@127.0.0.1:9/42"
#macro TEST_LOG "gmsentry_autotest_log.txt"
#macro TEST_ROUND "gmsentry_autotest_round.txt"

function test_kinds()
{
    if (os_browser != browser_not_a_browser) return ["js", "gml"];
    switch (os_type)
    {
        case os_android: return ["gml", "java", "null", "abort", "illegal", "throw", "stack"];
        case os_ios: case os_macosx: return ["gml", "null", "abort", "illegal", "throw", "objc", "stack"];
        default: return ["gml", "null", "abort", "illegal", "throw", "stack"];
    }
}

function test_create()
{
    var _round = file_exists(TEST_ROUND) ? string_split(t_read(TEST_ROUND), " ") : ["0", "0", "0"];
    global.T = {
        round: real(_round[0]), passed: real(_round[1]), failed: real(_round[2]), lines: "", ended: false, step_i: -1, step_name: "", until: 0, after: [], calls: [],
        data: {}, list: undefined, web: os_browser != browser_not_a_browser, kinds: test_kinds(), steps: [], crash_at: -1
    };
    var _T = global.T;
    if (_T.round == 0)
    {
        t_file(TEST_LOG, "");
        _T.steps = [
            ["dsn", t_dsn], ["time", t_time], ["json", t_json], ["paths", t_paths], ["stack lines", t_frames], ["error names", t_types], ["ids and checksums", t_ids],
            ["before init", t_before], ["bad init", t_bad], ["init", t_init], ["message", t_message], ["everything", t_everything], ["exception", t_exception], ["thrown text", t_thrown],
            ["repeats", t_repeats], ["too many", t_many], ["sampling", t_sampling], ["before_send", t_before_send], ["attachments", t_attachments], ["screenshot", t_screenshot],
            ["feedback", t_feedback], ["own event", t_own_event], ["no server", t_dead], ["server trouble", t_500], ["rate limits", t_429], ["refused", t_413],
            ["queue limit", t_queue], ["off switch", t_off], ["consent", t_consent], ["consent no", t_consent_no], ["delete data", t_delete], ["privacy", t_privacy],
            ["session errors", t_session], ["random", t_random], ["again and again", t_again], ["hang", t_hang]
        ];
    }
    else _T.steps = [["after crash " + _T.kinds[_T.round - 1], t_after_crash]];
    if (_T.round < array_length(_T.kinds)) array_push(_T.steps, ["crash " + _T.kinds[_T.round], t_crash]);
    // a mistake in a test must not wait at an error box
    exception_unhandled_handler(function(_e)
    {
        t_log("CRASH in " + global.T.step_name + ": " + __sentry_text(is_struct(_e) ? _e[$ "longMessage"] : _e));
        global.T.failed++;
        t_end();
        return 0;
    });
    t_next();
}

function test_step()
{
    var _T = global.T, _now = current_time, _list = _T.after;
    _T.after = [];
    for (var _i = 0; _i < array_length(_list); _i++)
    {
        if (_now >= _list[_i][0]) _list[_i][1]();
        else array_push(_T.after, _list[_i]);
    }
    if (_T.crash_at >= 0 && _now > _T.crash_at)
    {
        _T.crash_at = -1;
        var _kind = _T.kinds[_T.round];
        t_log("CRASH NOW " + _kind);
        t_file(TEST_ROUND, string(_T.round + 1) + " " + string(_T.passed) + " " + string(_T.failed));
        _T.until = _now + 15000;
        sentry_test_crash(_kind);
        return;
    }
    if (!_T.ended && _now > _T.until)
    {
        t_ok(false, "took too long");
        if (string_pos("crash ", _T.step_name) == 1) t_end(); else t_next();
    }
    if (_T.ended && _now > _T.until && !_T.web) game_end(_T.failed > 0 ? 1 : 0);
}

function test_http()
{
    var _T = global.T;
    if (async_load[? "status"] == 1) return;
    for (var _i = 0; _i < array_length(_T.calls); _i++)
    {
        if (_T.calls[_i][0] != async_load[? "id"]) continue;
        var _f = _T.calls[_i][1];
        array_delete(_T.calls, _i, 1);
        _f(async_load[? "http_status"], async_load[? "result"]);
        return;
    }
}

function test_draw()
{
    var _T = global.T;
    ui_begin(#10202E);
    ui_text(20, 20, "GMSentry self-test: " + _T.step_name, 24, c_white);
    ui_text(20, 60, string(_T.passed) + " right, " + string(_T.failed) + " wrong" + (_T.ended ? ". Finished" : ""), 24, _T.failed > 0 ? #FF8A80 : #A5E6C8);
    var _lines = string_split(_T.lines, "\n"), _y = 110;
    for (var _i = max(0, array_length(_lines) - 18); _i < array_length(_lines); _i++) { ui_text(20, _y, _lines[_i], 16, #C8D3DF, display_get_gui_width() - 40, fa_left, 1); _y += 22; }
}

// ---- the framework

function t_read(_name) { var _f = file_text_open_read(_name), _t = file_text_read_string(_f); file_text_close(_f); return _t; }
function t_file(_name, _text) { var _f = file_text_open_write(_name); file_text_write_string(_f, _text); file_text_close(_f); }
function t_log(_text)
{
    show_debug_message("[GMSentry autotest] " + _text);
    global.T.lines += _text + "\n";
    var _f = file_text_open_append(TEST_LOG);
    file_text_write_string(_f, _text);
    file_text_writeln(_f);
    file_text_close(_f);
}
function t_ok(_ok, _text)
{
    var _T = global.T;
    if (_ok) _T.passed++;
    else { _T.failed++; t_log("FAIL " + _T.step_name + ": " + _text); }
    return _ok;
}
function t_is(_a, _b, _text) { return t_ok(typeof(_a) == typeof(_b) ? _a == _b : (is_numeric(_a) && is_numeric(_b) && _a == _b), _text + ": " + __sentry_text(_a) + " instead of " + __sentry_text(_b)); }
/// A field deep in a struct: t_get(event, "contexts.game.room_name"). Undefined when something is missing
function t_get(_s, _path)
{
    var _parts = string_split(_path, ".");
    for (var _i = 0; _i < array_length(_parts); _i++)
    {
        if (is_array(_s)) { var _n = real(_parts[_i]); if (_n < 0) _n += array_length(_s); _s = _n >= 0 && _n < array_length(_s) ? _s[_n] : undefined; }
        else _s = is_struct(_s) ? _s[$ _parts[_i]] : undefined;
    }
    return _s;
}
function t_after(_ms, _f) { array_push(global.T.after, [current_time + _ms, _f]); }
function t_http(_path, _f)
{
    var _m = ds_map_create(), _id = http_request(TEST_URL + _path, "GET", _m, "");
    ds_map_destroy(_m);
    array_push(global.T.calls, [_id, _f]);
}
/// Waits until _cond() is true (checks every 50 ms), then calls _then(true), or _then(false) after _ms
function t_wait(_cond, _ms, _then) { __t_wait_loop(_cond, current_time + _ms, _then); }
function __t_wait_loop(_cond, _end, _then)
{
    if (_cond()) { _then(true); return; }
    if (current_time > _end) { _then(false); return; }
    var _ctx = { c: _cond, e: _end, t: _then };
    t_after(50, method(_ctx, function() { __t_wait_loop(c, e, t); }));
}
function t_next()
{
    var _T = global.T;
    _T.after = [];
    _T.data = {};
    _T.step_i++;
    _T.until = current_time + 45000;
    if (_T.step_i >= array_length(_T.steps)) { t_end(); return; }
    _T.step_name = _T.steps[_T.step_i][0];
    t_log("step " + _T.step_name + " at " + string(floor(current_time / 100) / 10) + " s");
    var _f = _T.steps[_T.step_i][1];
    _f();
}
function t_end()
{
    var _T = global.T;
    _T.ended = true;
    _T.after = [];
    sentry_close();
    _T.until = current_time + 1500;
    if (file_exists(TEST_ROUND)) file_delete(TEST_ROUND);
    t_log("done pass=" + string(_T.passed) + " fail=" + string(_T.failed) + " GMSentry " + sentry_get_version() + " (" + __sentry_native_info() + ") os " + string(os_type) + " browser " + string(os_browser) + " " + GM_runtime_version);
    t_log(_T.failed == 0 && _T.passed > 250 ? "RESULT=PASS" : "RESULT=FAIL");
}

function t_options()
{
    var _o = new SentryOptions();
    _o.release = "gmsentry-test@1.2.3";
    _o.environment = "test";
    _o.crash_message = "";
    _o.catch_errors = false;        // so mistakes in this test are seen
    _o.debug = environment_get_variable("GMSENTRY_DEBUG") == "1";
    return _o;
}
/// Starts from nothing: no waiting reports, an empty server, then sentry_init
function t_fresh(_options, _then)
{
    sentry_close();
    sentry_delete_data();
    global.T.data.options = _options;
    global.T.data.go = _then;
    t_http("/test/reset", function(_status, _r)
    {
        t_is(_status, 200, "the pretend server answers");
        if (global.T.data.options != undefined) t_ok(sentry_init(TEST_DSN, global.T.data.options), "init: " + sentry_get_last_error_text());
        global.T.data.go();
    });
}
/// Waits until everything was sent, then asks the server what it got: _then(list)
function t_sent(_then)
{
    global.T.data.then_ = _then;
    t_wait(function() { return sentry_get_pending() == 0; }, 20000, function(_ok)
    {
        t_ok(_ok, "everything sent (" + string(sentry_get_pending()) + " wait)");
        t_list(global.T.data.then_);
    });
}
function t_list(_then)
{
    global.T.data.then_list = _then;
    t_http("/test/list", function(_status, _text)
    {
        var _r = undefined;
        try { _r = json_parse(_text); } catch (_e) { t_ok(false, "the list of the server is JSON"); _r = { envelopes: [], problems: [], refused: 0 }; }
        t_is(array_length(_r.problems), 0, "problems the server saw: " + __sentry_text(_r.problems));
        global.T.data.then_list(_r);
    });
}
/// The n-th event (or "feedback") the server got, and how many there are
function t_events(_r, _type = "event")
{
    var _out = [];
    for (var _i = 0; _i < array_length(_r.envelopes); _i++)
    {
        var _items = _r.envelopes[_i].items;
        for (var _k = 0; _k < array_length(_items); _k++) if (_items[_k].type == _type) array_push(_out, _items[_k].json);
    }
    return _out;
}
/// The attachments that came with event _n
function t_files(_r, _n = 0)
{
    var _out = [];
    for (var _i = 0; _i < array_length(_r.envelopes); _i++)
    {
        var _items = _r.envelopes[_i].items, _is = false, _found = [];
        for (var _k = 0; _k < array_length(_items); _k++) { if (_items[_k].type == "event") _is = true; if (_items[_k].type == "attachment") array_push(_found, _items[_k]); }
        if (_is) { if (_n == 0) return _found; _n--; }
    }
    return _out;
}
function t_mode(_query, _then) { global.T.data.then_mode = _then; t_http("/test/mode?" + _query, function(_status, _r) { t_is(_status, 200, "mode"); global.T.data.then_mode(); }); }

// ---- without a server

function t_dsn()
{
    var _d = __sentry_parse_dsn("https://abc123@o1.ingest.sentry.io/456");
    t_is(_d.url, "https://o1.ingest.sentry.io/api/456/envelope/", "url");
    t_is(_d.key, "abc123", "key");
    _d = __sentry_parse_dsn("  http://k:secret@localhost:9000/some/where/7/  ");
    t_is(_d.url, "http://localhost:9000/some/where/api/7/envelope/", "url with a path");
    t_is(_d.key, "k", "an old DSN's secret stays out");
    var _bad = ["", "abc", "https://o1.ingest.sentry.io/456", "ftp://a@b/1", "https://a@b", "https://a@b/", "https://@b/1", "https://a@/1", "https://a b@c/1", "https://a@b/1 2", undefined, 5, "https://a@b/%/", "://"];
    for (var _i = 0; _i < array_length(_bad); _i++) t_ok(__sentry_parse_dsn(_bad[_i]) == undefined, "no DSN: " + __sentry_text(_bad[_i]));
    t_next();
}
function t_time()
{
    t_is(__sentry_iso(0), "1970-01-01T00:00:00.000Z", "zero");
    t_is(__sentry_iso(951782400), "2000-02-29T00:00:00.000Z", "leap day");
    t_is(__sentry_iso(1709251199.999), "2024-02-29T23:59:59.999Z", "last moment of a leap day");
    t_is(__sentry_iso(1709251199.9999), "2024-03-01T00:00:00.000Z", "rounds up into the next day");
    t_is(__sentry_iso(4102444800), "2100-01-01T00:00:00.000Z", "2100");
    t_is(__sentry_iso(4107542400), "2100-03-01T00:00:00.000Z", "2100 has no leap day");
    t_is(__sentry_iso(1798761599.25), "2026-12-31T23:59:59.250Z", "end of a year");
    var _tz = date_get_timezone();
    date_set_timezone(timezone_local);
    var _a = __sentry_unix();
    t_is(date_get_timezone(), timezone_local, "the game's time zone stays");
    date_set_timezone(timezone_utc);
    t_ok(abs(_a - __sentry_unix()) < 5, "the same in every time zone");
    date_set_timezone(_tz);
    t_next();
}
function t_json()
{
    t_is(__sentry_json({ a: 5 }), "{\"a\":5}", "whole number");
    t_is(__sentry_json([1.5, -0.25, 0, -3, 1000000, 0.1]), "[1.5,-0.25,0,-3,1000000,0.1]", "numbers");
    t_is(__sentry_json([NaN, infinity, undefined, true, false]), "[null,null,null,true,false]", "things without a number");
    t_is(__sentry_json(0.0000001), "0", "very small");
    t_is(__sentry_json(int64(9007199254740993)), "9007199254740993", "int64");
    var _t = "a\"b\\c\nd\te\u00e9\u4e16", _back = json_parse(__sentry_json({ t: _t }));
    t_is(_back.t, _t, "text there and back");
    t_is(__sentry_json({ __pairs: [["health", 3], ["x", 1], ["id", "p1"], ["none", undefined]] }), "{\"health\":3,\"x\":1,\"id\":\"p1\"}", "pairs keep names of GameMaker");
    var _ring = { a: 1 };
    _ring.me = _ring;
    t_ok(string_length(__sentry_json(_ring)) < 2000, "a struct inside itself ends");
    _ring.me = undefined;
    t_is(__sentry_json({ f: function() { return 1; }, b: 2 }), "{\"b\":2}", "functions stay out");
    t_ok(is_string(__sentry_json({ w: self.id, s: fnt_ui, b: application_surface })), "references are text");
    json_parse(__sentry_json({ w: self.id, s: fnt_ui, b: application_surface }));
    t_ok(string_length(__sentry_json(string_repeat("x", 300000))) < 100100, "very long text is cut");
    t_ok(string_length(__sentry_json(array_create(5000, 1))) < 2100, "very long lists are cut");
    t_next();
}
function t_paths()
{
    var _keep = global.__sentry;
    global.__sentry = undefined;
    t_is(__sentry_clean("C:\\Users\\Ann Lee\\AppData\\x.txt"), "C:\\Users\\~\\AppData\\x.txt", "Windows");
    t_is(__sentry_clean("c:/users/ann/x"), "c:/users/~/x", "Windows with /");
    t_is(__sentry_clean("/Users/ann/Library and /home/bob/.config"), "/Users/~/Library and /home/~/.config", "two names");
    t_is(__sentry_clean("/home/bob"), "/home/~", "at the end");
    t_is(__sentry_clean("Players are users of this"), "Players are users of this", "other text stays");
    t_is(__sentry_clean(""), "", "empty");
    t_is(__sentry_clean("/home/\u0130smail/a"), "/home/~/a", "letters that get longer in lower case");
    global.__sentry = _keep;
    t_next();
}
function t_frames()
{
    var _f = __sentry_frame("gml_Object_obj_hero_Step_0 (line 12)");
    t_is(_f[$ "function"], "obj_hero Step_0", "object");
    t_is(_f.filename, "objects/obj_hero/Step_0.gml", "file of the event");
    t_is(_f.lineno, 12, "line");
    _f = __sentry_frame("gml_Object_obj_Step_Create_0_Collision_obj_wall:3");
    t_is(_f[$ "function"], "obj_Step_Create_0 Collision_obj_wall", "an object with the name of an event");
    t_is(_f.lineno, 3, "line after a colon");
    _f = __sentry_frame("gml_Script_hurt (line 7)");
    t_is(_f[$ "function"], "hurt", "function");
    _f = __sentry_frame("gml_Script_anon@120@hit@scr_enemy (line 2)");
    t_is(_f[$ "function"], "function in scr_enemy", "function without a name");
    _f = __sentry_frame("gml_Script_hit@gml_Object_obj_hero_Create_0 (line 2)");
    t_is(_f[$ "function"], "hit in obj_hero Create_0", "function inside an event");
    t_is(_f.filename, "objects/obj_hero/Create_0.gml", "its file");
    _f = __sentry_frame("gml_GlobalScript_scr_a (line 1)");
    t_is(_f.filename, "scripts/scr_a/scr_a.gml", "script file");
    _f = __sentry_frame("gml_RoomCC_rm_a_4_Create (line 1)");
    t_is(_f[$ "function"], "rm_a_4_Create", "creation code");
    t_ok(__sentry_frame("") == undefined, "nothing");
    _f = __sentry_frame("function _hit(Ann, 12, [unknown])");
    t_is(_f[$ "function"], "_hit", "browser");
    t_is(_f.raw_function, "_hit", "without the arguments: they could be anything");
    _f = __sentry_frame("???");
    t_is(_f[$ "function"], "???", "something else");
    t_is(array_length(__sentry_frames(["a:1", "b:2", 0], 0)), 2, "the 0 at the end stays out");
    var _two = __sentry_frames(["new:1", "old:2"], 0);
    _f = _two[1];
    t_is(_f[$ "function"], "new", "newest last");
    t_next();
}
function t_types()
{
    t_is(__sentry_error_type("Variable <unknown_object>.hp(100, -2147483648) not set before reading it."), "VariableNotSet", "not set");
    t_is(__sentry_error_type("Push :: Execution Error - Variable Index [9] out of range [3] - -7.a(0,9)"), "OutOfRange", "array");
    t_is(__sentry_error_type("something"), "GMLError", "else");
    t_is(__sentry_message("bad thing\n at gml_Script_a (line 1)\n"), "bad thing", "message without the stack");
    t_is(__sentry_message(""), "no message", "no message");
    t_next();
}
function t_ids()
{
    var _seen = ds_map_create(), _good = true;
    repeat (300) { var _u = __sentry_uuid(); if (string_length(_u) != 32 || string_lower(_u) != _u || ds_map_exists(_seen, _u)) _good = false; _seen[? _u] = 1; }
    ds_map_destroy(_seen);
    t_ok(_good, "300 different ids");
    var _b = buffer_create(9, buffer_fixed, 1);
    buffer_write(_b, buffer_text, "123456789");
    t_is(__sentry_crc(_b, 0, 9), 3421780262, "checksum");
    buffer_delete(_b);
    t_next();
}

// ---- wrong order, wrong values

function t_before()
{
    sentry_close();
    sentry_delete_data();
    t_ok(!sentry_is_ready(), "not ready");
    t_is(sentry_capture_message("a"), "", "message");
    t_is(sentry_get_last_error(), SentryError.NotReady, "NotReady");
    t_is(sentry_capture_exception({ message: "b" }), "", "exception");
    t_is(sentry_capture_feedback("c"), "", "feedback");
    t_is(sentry_capture_event({ message: "d" }), "", "event");
    t_ok(!sentry_set_tag("a", "b"), "tag");
    t_ok(!sentry_set_context("a", {}), "context");
    t_ok(!sentry_set_user("a"), "user");
    t_ok(!sentry_add_attachment("a", "b"), "attachment");
    t_ok(!sentry_set_enabled(true), "enabled");
    t_ok(!sentry_set_consent(true), "consent");
    sentry_add_breadcrumb("a");
    sentry_clear_breadcrumbs();
    sentry_clear_user();
    sentry_remove_attachment("a");
    sentry_log("a line before init");
    sentry_flush();
    sentry_close();
    t_is(sentry_get_pending(), 0, "nothing waits");
    t_is(sentry_get_consent(), -1, "consent unknown");
    t_ok(!sentry_crashed_last_run(), "no crash known");
    t_ok(!file_exists("gmsentry/queue.json"), "no file");
    t_next();
}
function t_bad()
{
    t_ok(!sentry_init(""), "empty DSN");
    t_is(sentry_get_last_error(), SentryError.BadDsn, "BadDsn");
    t_ok(!sentry_init(undefined), "no DSN");
    t_ok(!sentry_is_ready(), "not ready");
    t_next();
}

// ---- with the pretend server

function t_init()
{
    t_fresh(t_options(), function()
    {
        t_ok(sentry_is_ready(), "ready");
        t_is(sentry_get_consent(), 1, "consent is not asked for");
        t_ok(global.T.web || sentry_catches_native_crashes(), "native crashes are caught");
        t_sent(function(_r)
        {
            var _s = t_events(_r, "session");
            t_is(array_length(_r.envelopes), 1, "only the session");
            t_is(array_length(_s), 1, "a session");
            t_is(t_get(_s, "0.init"), true, "init");
            t_is(t_get(_s, "0.status"), "ok", "status");
            t_is(t_get(_s, "0.attrs.release"), "gmsentry-test@1.2.3", "release");
            t_is(instance_number(obj_sentry), 1, "one object");
            t_next();
        });
    });
}
function t_message()
{
    t_fresh(t_options(), function()
    {
        global.T.data.id = sentry_capture_message("Hello \u4e16\u754c \"quoted\"\nsecond line", "warning", { stack: true });
        t_is(string_length(global.T.data.id), 32, "id");
        t_is(sentry_get_last_event_id(), global.T.data.id, "last id");
        t_is(sentry_capture_message("x", "loud"), "", "bad level");
        t_is(sentry_get_last_error(), SentryError.BadArgument, "BadArgument");
        t_sent(function(_r)
        {
            var _e = t_events(_r);
            t_is(array_length(_e), 1, "one event");
            t_is(t_get(_e, "0.event_id"), global.T.data.id, "the same id");
            t_is(t_get(_e, "0.message.formatted"), "Hello \u4e16\u754c \"quoted\"\nsecond line", "text");
            t_is(t_get(_e, "0.level"), "warning", "level");
            t_is(t_get(_e, "0.environment"), "test", "environment");
            t_ok(is_array(t_get(_e, "0.threads.values.0.stacktrace.frames")), "stack on request");
            t_ok(t_get(_e, "0.user") == undefined, "nobody by default");
            t_ok(t_get(_e, "0.breadcrumbs") == undefined || !is_array(t_get(_e, "0.breadcrumbs")), "breadcrumbs");
            t_is(t_get(_e, "0.contexts.runtime.name"), "GameMaker", "runtime");
            t_is(t_get(_e, "0.contexts.game.room_name"), "rm_test", "room");
            t_ok(global.T.web || is_string(t_get(_e, "0.contexts.os.name")), "system");
            t_log("device: " + __sentry_text(t_get(_e, "0.contexts.os")) + " " + __sentry_text(t_get(_e, "0.contexts.device")) + " " + __sentry_text(t_get(_e, "0.contexts.gpu")));
            t_next();
        });
    });
}
function t_everything()
{
    var _o = t_options();
    _o.dist = "77";
    _o.max_breadcrumbs = 5;
    t_fresh(_o, function()
    {
        t_ok(sentry_set_tag("level name", "for\nest"), "tag");
        sentry_set_tag("number", 12);
        sentry_set_tag("gone", 1);
        sentry_remove_tag("gone");
        t_ok(!sentry_set_tag("", 1), "a tag without a name");
        sentry_set_tag(string_repeat("n", 60), string_repeat("v", 500));
        sentry_set_context("hero", { weapon: "bow", arrows: 12, where: [1, 2.5] });
        sentry_set_context("old", { a: 1 });
        sentry_remove_context("old");
        t_ok(!sentry_set_context("bad", 5), "a context that is no struct");
        sentry_set_user("p1", "Ann", "ann@example.com", { guild: "Owls" });
        for (var _i = 0; _i < 9; _i++) sentry_add_breadcrumb("crumb " + string(_i), "test", "info", { step_number: _i });
        sentry_capture_message("everything", "info", { tags: { extra_tag: "yes" }, extra: { note: "n" }, fingerprint: ["a", "b"], level: "debug" });
        t_sent(function(_r)
        {
            var _e = t_events(_r)[0];
            t_is(t_get(_e, "dist"), "77", "dist");
            t_is(t_get(_e, "level"), "debug", "level of the hint");
            t_is(t_get(_e, "tags.level_name"), "for est", "tag");
            t_is(t_get(_e, "tags.number"), "12", "a number as a tag");
            t_ok(t_get(_e, "tags.gone") == undefined, "removed tag");
            t_is(t_get(_e, "tags.extra_tag"), "yes", "tag of the hint");
            t_is(string_length(t_get(_e, "tags." + string_repeat("n", 32))), 200, "long tag is cut");
            t_is(t_get(_e, "contexts.hero.weapon"), "bow", "context");
            t_is(t_get(_e, "contexts.hero.where.1"), 2.5, "list in a context");
            t_ok(t_get(_e, "contexts.old") == undefined, "removed context");
            t_is(t_get(_e, "user.username"), "Ann", "user");
            t_is(t_get(_e, "user.email"), "ann@example.com", "e-mail given by the game");
            t_is(t_get(_e, "user.data.guild"), "Owls", "more about the user");
            t_is(t_get(_e, "extra.note"), "n", "extra");
            t_is(t_get(_e, "fingerprint.1"), "b", "fingerprint");
            t_is(array_length(t_get(_e, "breadcrumbs.values")), 5, "newest breadcrumbs only");
            t_is(t_get(_e, "breadcrumbs.values.-1.message"), "crumb 8", "last breadcrumb");
            t_is(t_get(_e, "breadcrumbs.values.-1.data.step_number"), 8, "its data");
            sentry_clear_user();
            sentry_clear_breadcrumbs();
            sentry_capture_message("after clearing");
            t_sent(function(_r2)
            {
                var _e2 = t_events(_r2)[1];
                t_ok(t_get(_e2, "user") == undefined, "user cleared");
                t_ok(t_get(_e2, "breadcrumbs") == undefined, "breadcrumbs cleared");
                t_next();
            });
        });
    });
}
function test_broken_function() { var _list = [1, 2, 3]; return _list[7]; }
function t_exception()
{
    t_fresh(t_options(), function()
    {
        try { test_broken_function(); t_ok(false, "no error"); } catch (_e) { t_is(string_length(sentry_capture_exception(_e)), 32, "id"); }
        t_sent(function(_r)
        {
            var _x = t_get(t_events(_r), "0.exception.values.0");
            t_ok(is_struct(_x), "exception");
            t_log("exception: " + __sentry_text(t_get(_x, "type")) + " | " + __sentry_text(t_get(_x, "value")) + " | " + __sentry_text(t_get(_x, "stacktrace.frames")));
            t_is(t_get(_x, "type"), "OutOfRange", "type");
            t_is(t_get(_x, "mechanism.handled"), true, "handled");
            t_ok(string_pos("gml_Script", t_get(_x, "value")) == 0, "no stack in the message");
            t_ok(array_length(t_get(_x, "stacktrace.frames") ?? []) >= 1, "frames");
            if (!global.T.web) t_is(t_get(_x, "stacktrace.frames.-1.function"), "test_broken_function", "the newest function is last");
            t_next();
        });
    });
}
function t_thrown()
{
    t_fresh(t_options(), function()
    {
        try { throw "out of cheese"; } catch (_e) { sentry_capture_exception(_e); }
        try { throw { code: 5 }; } catch (_e) { sentry_capture_exception(_e); }
        sentry_capture_exception(undefined);
        t_sent(function(_r)
        {
            var _e = t_events(_r);
            t_is(array_length(_e), 3, "three events");
            t_is(t_get(_e, "0.exception.values.0.type"), "Thrown", "type");
            t_is(t_get(_e, "0.exception.values.0.value"), "out of cheese", "text");
            t_next();
        });
    });
}
function t_repeats()
{
    t_fresh(t_options(), function()
    {
        var _ids = 0;
        for (var _i = 0; _i < 10; _i++) if (sentry_capture_message("the same") != "") _ids++;
        t_is(_ids, 1, "one of ten");
        t_is(sentry_get_last_error(), SentryError.Repeated, "Repeated");
        t_ok(sentry_capture_message("another") != "", "another one goes");
        t_sent(function(_r) { t_is(array_length(t_events(_r)), 2, "two events"); t_next(); });
    });
}
function t_many()
{
    var _o = t_options();
    _o.max_per_minute = 4;
    t_fresh(_o, function()
    {
        var _ids = 0;
        for (var _i = 0; _i < 10; _i++) if (sentry_capture_message("number " + string(_i)) != "") _ids++;
        t_is(_ids, 4, "four of ten");
        t_is(sentry_get_last_error(), SentryError.TooMany, "TooMany");
        t_sent(function(_r) { t_is(array_length(t_events(_r)), 4, "four events"); t_next(); });
    });
}
function t_sampling()
{
    var _n = 0;
    repeat (2000) if (__sentry_sample(0.25)) _n++;
    t_ok(_n > 380 && _n < 620, "about a quarter: " + string(_n) + " of 2000");
    var _o = t_options();
    _o.sample_rate = 0;
    t_fresh(_o, function()
    {
        t_is(sentry_capture_message("a"), "", "left out");
        t_is(sentry_get_last_error(), SentryError.Sampled, "Sampled");
        t_sent(function(_r) { t_is(array_length(t_events(_r)), 0, "none"); t_next(); });
    });
}
function t_before_send()
{
    var _o = t_options();
    _o.before_send = function(_event)
    {
        if (_event.message.formatted == "drop me") return undefined;
        if (_event.message.formatted == "break") throw "broken before_send";
        _event.message.formatted = "changed";
        _event.tags.seen = _event.tags.mark;
        _event.breadcrumbs = undefined;
        _event.event_id = "nonsense";
        return _event;
    };
    t_fresh(_o, function()
    {
        sentry_set_tag("mark", "m");
        sentry_add_breadcrumb("secret");
        t_ok(sentry_capture_message("keep me") != "", "goes");
        t_is(sentry_capture_message("drop me"), "", "dropped");
        t_is(sentry_get_last_error(), SentryError.Dropped, "Dropped");
        t_is(sentry_capture_message("break"), "", "a broken before_send sends nothing");
        t_sent(function(_r)
        {
            var _e = t_events(_r);
            t_is(array_length(_e), 1, "one event");
            t_is(t_get(_e, "0.message.formatted"), "changed", "changed");
            t_is(t_get(_e, "0.tags.seen"), "m", "new tag");
            t_is(string_length(t_get(_e, "0.event_id")), 32, "the id stays");
            t_next();
        });
    });
}
function t_attachments()
{
    t_fresh(t_options(), function()
    {
        var _b = buffer_create(256, buffer_fixed, 1);
        for (var _i = 0; _i < 256; _i++) buffer_write(_b, buffer_u8, _i);
        global.T.data.crc = __sentry_crc(_b, 0, 256);
        t_ok(sentry_add_attachment("bytes.bin", _b), "buffer");
        buffer_fill(_b, 0, buffer_u8, 0, 256);     // GMSentry has its own copy
        buffer_delete(_b);
        var _n = buffer_create(64, buffer_fixed, 1);     // in browsers a file must be made with a buffer to be attached
        buffer_fill(_n, 0, buffer_u8, 65, 64);
        buffer_save(_n, "gmsentry_autotest_note.txt");
        buffer_delete(_n);
        t_ok(sentry_add_attachment("note.txt", "gmsentry_autotest_note.txt", "text/plain"), "file");
        t_ok(sentry_add_attachment("missing.txt", "not_there.txt"), "a file that is not there");
        t_ok(!sentry_add_attachment("", "a"), "no name");
        t_ok(!sentry_add_attachment("a", -5), "no buffer");
        sentry_log("log line one from /home/bob/x");
        sentry_log("log line two");
        sentry_capture_message("with files", "info", { log: true });
        sentry_remove_attachment("bytes.bin");
        sentry_capture_message("with fewer files");
        t_sent(function(_r)
        {
            var _f = t_files(_r, 0);
            t_is(array_length(_f), 3, "three files");
            t_is(t_get(_f, "0.length"), 256, "size");
            t_is(t_get(_f, "0.crc"), global.T.data.crc, "the same bytes");
            t_is(t_get(_f, "1.text"), string_repeat("A", 64), "file");
            t_ok(string_pos("log line one from /home/~/x", t_get(_f, "2.text") ?? "") > 0, "log");
            t_is(array_length(t_files(_r, 1)), 1, "one file left");
            file_delete("gmsentry_autotest_note.txt");
            t_next();
        });
    });
}
function t_screenshot()
{
    t_fresh(t_options(), function()
    {
        surface_set_target(application_surface);
        draw_clear_alpha(c_navy, 0);
        for (var _i = 0; _i < 12; _i++) draw_rectangle_color(20 + _i * 40, 20, 50 + _i * 40, 200, make_color_hsv(_i * 20, 200, 250), c_white, c_red, c_green, false);
        surface_reset_target();
        var _start = get_timer();
        sentry_capture_message("with a picture", "info", { screenshot: true });
        var _ms = (get_timer() - _start) / 1000;
        t_log("time for a picture: " + string(_ms) + " ms");
        t_ok(_ms < 3000, "a picture may not stop the game for long");
        t_sent(function(_r)
        {
            var _p = t_get(t_files(_r), "0.png");
            t_ok(is_array(_p), "a picture");
            t_log("picture: " + __sentry_text(_p));
            t_ok(t_get(_p, "0") >= 100 && t_get(_p, "0") <= 1280, "width");
            t_ok(t_get(_p, "2") > 3, "more than one colour");
            t_next();
        });
    });
}
function t_feedback()
{
    t_fresh(t_options(), function()
    {
        t_is(sentry_capture_feedback("  "), "", "empty text");
        var _id = sentry_capture_message("something");
        t_ok(sentry_capture_feedback("I fell through the floor", "Ann", "ann@example.com", _id) != "", "feedback");
        t_ok(sentry_capture_feedback("Without a name") != "", "feedback without a name");
        t_sent(function(_r)
        {
            var _f = t_events(_r, "feedback");
            t_is(array_length(_f), 2, "two");
            t_is(t_get(_f, "0.contexts.feedback.message"), "I fell through the floor", "text");
            t_is(t_get(_f, "0.contexts.feedback.contact_email"), "ann@example.com", "e-mail");
            t_is(t_get(_f, "0.contexts.feedback.associated_event_id"), t_get(t_events(_r), "0.event_id"), "belongs to the event");
            t_ok(t_get(_f, "1.contexts.feedback.contact_email") == undefined, "nothing that was not given");
            t_next();
        });
    });
}
function t_own_event()
{
    t_fresh(t_options(), function()
    {
        t_is(sentry_capture_event("text"), "", "no struct");
        var _mine = { message: "own", level: "fatal", logger: "shop", tags: { a: "1" }, event_id: "0123456789ABCDEF0123456789abcdef" };
        t_is(sentry_capture_event(_mine), "0123456789abcdef0123456789abcdef", "own id");
        t_ok(_mine[$ "sdk"] == undefined, "the game's struct stays as it was");
        t_sent(function(_r)
        {
            t_is(t_get(t_events(_r), "0.logger"), "shop", "logger");
            t_is(t_get(t_events(_r), "0.tags.a"), "1", "tag");
            t_next();
        });
    });
}
function t_dead()
{
    t_fresh(undefined, function()
    {
        t_ok(sentry_init(TEST_DEAD, t_options()), "init without a server");
        global.T.data.id = sentry_capture_message("written without a connection");
        t_after(4000, function()
        {
            t_is(sentry_get_pending(), 2, "both wait");
            t_ok(file_exists("gmsentry/queue.json"), "on the device");
            sentry_close();
            // the next start has a connection
            t_ok(sentry_init(TEST_DSN, t_options()), "init");
            t_ok(!sentry_crashed_last_run(), "no crash");
            t_sent(function(_r)
            {
                t_is(array_length(t_events(_r)), 1, "one event");
                t_is(t_get(t_events(_r), "0.event_id"), global.T.data.id, "the old one");
                var _s = t_events(_r, "session");
                t_is(array_length(_s), 3, "old session, its end, new session");
                t_is(t_get(_s, "1.status"), "exited", "ended well");
                t_is(t_get(_s, "1.sid"), t_get(_s, "0.sid"), "the same session");
                t_ok(!file_exists("gmsentry/queue.json"), "no list left");
                t_next();
            });
        });
    });
}
function t_500()
{
    t_fresh(t_options(), function()
    {
        t_sent(function(_r)
        {
            t_mode("status=503&count=1", function()
            {
                sentry_capture_message("in trouble");
                t_after(2500, function()
                {
                    t_is(sentry_get_pending(), 1, "waits");
                    sentry_flush();
                    t_sent(function(_r2)
                    {
                        t_is(_r2.refused, 1, "refused once");
                        t_is(array_length(t_events(_r2)), 1, "then taken, once");
                        t_next();
                    });
                });
            });
        });
    });
}
function t_429()
{
    var _o = t_options();
    global.T.data.answers = [];
    _o.on_sent = function(_id, _ok, _status) { array_push(global.T.data.answers, [_id, _ok, _status]); };
    t_fresh(_o, function()
    {
        t_sent(function(_r)
        {
            t_mode("status=429&count=1&limits=4:error;transaction:key", function()
            {
                sentry_capture_message("too much");
                t_after(1500, function()
                {
                    t_is(sentry_get_pending(), 0, "dropped, as Sentry wants");
                    sentry_capture_message("held back");
                    sentry_capture_feedback("another kind");
                    t_after(1500, function()
                    {
                        t_is(sentry_get_pending(), 1, "errors wait, feedback goes");
                        sentry_flush();
                        t_is(sentry_get_pending(), 1, "flush does not break the limit");
                        t_sent(function(_r2)
                        {
                            t_is(array_length(t_events(_r2, "feedback")), 1, "feedback");
                            t_is(array_length(t_events(_r2)), 1, "the held back one came later");
                            var _a = global.T.data.answers;
                            t_is(array_length(_a), 3, "on_sent three times");
                            t_is(t_get(_a, "0.1"), false, "the first was refused");
                            t_is(t_get(_a, "0.2"), 429, "429");
                            t_is(t_get(_a, "2.1"), true, "the last went");
                            t_limits();
                            t_next();
                        });
                    });
                });
            });
        });
    });
}
function t_limits()
{
    var _s = { limits: [] };
    __sentry_learn_limits(_s, 200, "60:error;session:org:quota_exceeded:ns, 2700::organization, x", "", 100);
    t_is(array_length(_s.limits), 3, "three rules");
    t_is(_s.limits[0].until, 160, "until");
    t_ok(__sentry_limited(_s, "feedback", 110), "a rule for everything");
    _s.limits = [];
    __sentry_learn_limits(_s, 429, "", "7", 100);
    t_ok(__sentry_limited(_s, "session", 106), "Retry-After");
    t_ok(!__sentry_limited(_s, "session", 108), "is over");
    t_is(array_length(_s.limits), 0, "and forgotten");
    __sentry_learn_limits(_s, 200, "", "", 100);
    t_is(array_length(_s.limits), 0, "no rule");
}
function t_413()
{
    t_fresh(t_options(), function()
    {
        t_sent(function(_r)
        {
            t_mode("status=413&count=1", function()
            {
                sentry_capture_message("too big");
                sentry_capture_message("small");
                t_sent(function(_r2)
                {
                    t_is(_r2.refused, 1, "refused");
                    t_is(array_length(t_events(_r2)), 1, "not sent again");
                    t_next();
                });
            });
        });
    });
}
function t_queue()
{
    t_fresh(undefined, function()
    {
        var _o = t_options();
        _o.max_queue = 5;
        sentry_init(TEST_DEAD, _o);
        for (var _i = 0; _i < 12; _i++) sentry_capture_message("waiting " + string(_i));
        t_is(sentry_get_pending(), 5, "five at most");
        sentry_close();
        t_is(array_length(__sentry_queue_read()), 5, "five on the device");
        // a damaged list must not stop the game, and may not name files outside
        t_file("gmsentry/queue.json", "[{\"file\":\"gmsentry/../x\"},{\"file\":\"other.txt\"},5,null,{\"file\":\"gmsentry/report_x.envelope\",\"at\":\"a\"}]");
        t_ok(sentry_init(TEST_DEAD, _o), "init with a damaged list");
        t_is(sentry_get_pending(), 1, "only the new session");
        sentry_close();
        t_file("gmsentry/queue.json", "{{{");
        t_file("gmsentry/session.json", "{{{");
        t_ok(sentry_init(TEST_DEAD, _o), "init with damaged files");
        t_next();
    });
}
function t_off()
{
    t_fresh(t_options(), function()
    {
        t_sent(function(_r)
        {
            t_ok(sentry_set_enabled(false), "off");
            t_ok(!sentry_is_enabled(), "is off");
            t_is(sentry_capture_message("no"), "", "nothing is made");
            t_is(sentry_get_last_error(), SentryError.Off, "Off");
            sentry_add_breadcrumb("no");
            t_ok(!sentry_catches_native_crashes(), "crash catcher off");
            t_after(1500, function()
            {
                t_list(function(_r2)
                {
                    t_is(array_length(_r2.envelopes), 1, "nothing more came");
                    sentry_set_enabled(true);
                    t_ok(sentry_capture_message("yes") != "", "on again");
                    t_sent(function(_r3)
                    {
                        t_is(array_length(t_events(_r3)), 1, "one event");
                        t_ok(t_get(t_events(_r3), "0.breadcrumbs") == undefined || t_get(t_events(_r3), "0.breadcrumbs.values.0.message") != "no", "no breadcrumb of the time between");
                        t_next();
                    });
                });
            });
        });
    });
}
function t_consent()
{
    var _o = t_options();
    _o.require_consent = true;
    t_fresh(_o, function()
    {
        t_is(sentry_get_consent(), -1, "not decided");
        t_ok(!sentry_catches_native_crashes(), "crash catcher waits");
        t_ok(sentry_capture_message("before the answer") != "", "kept in memory");
        t_after(1500, function()
        {
            t_ok(!file_exists("gmsentry/queue.json") && !file_exists("gmsentry/session.json") && !file_exists("gmsentry/log.txt"), "nothing written");
            t_list(function(_r)
            {
                t_is(array_length(_r.envelopes), 0, "nothing sent");
                t_ok(sentry_set_consent(true), "yes");
                t_sent(function(_r2)
                {
                    t_is(array_length(t_events(_r2)), 1, "now it goes");
                    t_is(array_length(t_events(_r2, "session")), 1, "and a session");
                    sentry_close();
                    var _again = t_options();
                    _again.require_consent = true;
                    sentry_init(TEST_DSN, _again);
                    t_is(sentry_get_consent(), 1, "remembered");
                    t_next();
                });
            });
        });
    });
}
function t_consent_no()
{
    var _o = t_options();
    _o.require_consent = true;
    t_fresh(_o, function()
    {
        sentry_capture_message("before the answer");
        sentry_set_consent(false);
        t_is(sentry_get_pending(), 0, "forgotten");
        t_is(sentry_capture_message("after"), "", "nothing is made");
        t_is(sentry_get_last_error(), SentryError.NoConsent, "NoConsent");
        sentry_close();
        var _again = t_options();
        _again.require_consent = true;
        sentry_init(TEST_DSN, _again);
        t_is(sentry_get_consent(), 0, "remembered");
        t_after(1500, function()
        {
            t_list(function(_r)
            {
                t_is(array_length(_r.envelopes), 0, "nothing was ever sent");
                sentry_set_consent(true);
                sentry_set_consent(false);
                t_is(sentry_get_pending(), 0, "changed their mind twice: nothing waits");
                t_next();
            });
        });
    });
}
function t_delete()
{
    t_fresh(undefined, function()
    {
        sentry_init(TEST_DEAD, t_options());
        sentry_capture_message("a");
        sentry_set_user("p");
        sentry_delete_data();
        t_is(sentry_get_pending(), 0, "nothing waits");
        t_ok(global.__sentry.user == undefined, "no user");
        t_ok(!file_exists("gmsentry/queue.json"), "no list");
        sentry_close();
        sentry_delete_data();
        t_ok(!file_exists("gmsentry/queue.json") && !file_exists("gmsentry/session.json") && !file_exists("gmsentry/consent.json"), "no files");
        if (!global.T.web)
        {
            t_is(file_find_first("gmsentry/report_*.envelope", fa_none), "", "no reports");
            file_find_close();
        }
        t_next();
    });
}
function t_privacy()
{
    var _o = t_options();
    _o.send_device_info = false;
    t_fresh(_o, function()
    {
        sentry_capture_message("path " + (global.T.web ? "/home/bob/x" : game_save_id));
        t_sent(function(_r)
        {
            var _e = t_events(_r)[0];
            t_ok(t_get(_e, "contexts.os") == undefined && t_get(_e, "contexts.device") == undefined && t_get(_e, "contexts.gpu") == undefined, "no device");
            t_ok(t_get(_e, "user") == undefined, "no user");
            t_next();     // the server looks for user names in paths and for personal fields in every envelope
        });
    });
}
function t_session()
{
    t_fresh(t_options(), function()
    {
        try { throw "one"; } catch (_e) { sentry_capture_exception(_e); }
        sentry_capture_message("no error", "info");
        sentry_capture_message("an error", "error");
        t_after(1500, function()
        {
            sentry_close();
            sentry_init(TEST_DSN, t_options());
            t_sent(function(_r)
            {
                var _s = t_events(_r, "session"), _end = undefined;
                for (var _i = 0; _i < array_length(_s); _i++) if (_s[_i].status == "exited") _end = _s[_i];
                t_is(t_get(_end, "errors"), 2, "two errors");
                t_ok((t_get(_end, "duration") ?? -1) >= 1, "duration");
                // a game that was killed leaves its session behind
                sentry_close();
                t_file("gmsentry/session.json", __sentry_json({ sid: string_repeat("a", 32), started: __sentry_iso(__sentry_unix() - 60), begin: 0, errors: 1, release: "gmsentry-test@1.2.2", environment: "test" }));
                if (global.T.web) { file_delete("gmsentry/session.json"); t_next(); return; }
                sentry_init(TEST_DSN, t_options());
                t_ok(!sentry_crashed_last_run(), "killed is not crashed");
                t_sent(function(_r2)
                {
                    var _s2 = t_events(_r2, "session"), _old = undefined;
                    for (var _i = 0; _i < array_length(_s2); _i++) if (_s2[_i].sid == string_repeat("a", 32)) _old = _s2[_i];
                    t_is(t_get(_old, "status"), "abnormal", "abnormal");
                    t_is(t_get(_old, "attrs.release"), "gmsentry-test@1.2.2", "with its own release");
                    t_next();
                });
            });
        });
    });
}
function t_random()
{
    random_set_seed(77);
    var _a = [];
    repeat (3) array_push(_a, irandom(1000000));
    random_set_seed(77);
    var _b = [irandom(1000000)];
    sentry_close();
    sentry_init(TEST_DEAD, t_options());
    sentry_add_breadcrumb("x");
    sentry_capture_message("y");
    array_push(_b, irandom(1000000));
    array_push(_b, irandom(1000000));
    t_ok(_a[0] == _b[0] && _a[1] == _b[1] && _a[2] == _b[2], "the game's random numbers stay the same");
    sentry_close();
    t_next();
}
function t_again()
{
    t_fresh(undefined, function()
    {
        // 30 times open and close, also twice in a row
        repeat (30) { sentry_init(TEST_DSN, t_options()); sentry_init(TEST_DSN, t_options()); sentry_capture_message("round"); sentry_close(); sentry_close(); }
        t_ok(!sentry_is_ready(), "closed");
        t_is(instance_number(obj_sentry), 0, "no object left");
        sentry_init(TEST_DSN, t_options());
        t_sent(function(_r) { t_ok(array_length(t_events(_r)) >= 1, "it still works"); t_next(); });
    });
}
function t_hang()
{
    if (global.T.web || os_type == os_android || os_type == os_ios) { t_log("not on this platform"); t_next(); return; }
    var _o = t_options();
    _o.hang_seconds = 1;
    t_fresh(_o, function()
    {
        sentry_set_tag("kind", "hang");
        t_after(1500, function()
        {
            var _t0 = current_time, _n = 0;
            while (current_time - _t0 < 3500 && _n < 2000000000) _n++;      // the game stands still
            t_wait(function() { return sentry_get_last_event_id() != ""; }, 10000, function(_ok)
            {
                t_ok(_ok, "a report of the hang");
                t_sent(function(_r)
                {
                    var _e = t_events(_r)[0];
                    t_is(t_get(_e, "tags.kind"), "hang", "tag");
                    t_is(t_get(_e, "level"), "error", "an error, not a crash");
                    t_ok(array_length(t_get(_e, "exception.values.0.stacktrace.frames") ?? []) > 0, "where it stood still");
                    t_ok(!sentry_crashed_last_run(), "no crash");
                    t_next();
                });
            });
        });
    });
}

// ---- real crashes

function t_crash()
{
    var _o = t_options();
    _o.catch_errors = true;
    _o.attach_log = true;
    _o.attach_screenshot = true;
    t_fresh(_o, function()
    {
        var _kind = global.T.kinds[global.T.round];
        sentry_set_tag("kind", _kind);
        sentry_set_user("tester");
        sentry_set_context("hero", { weapon: "bow" });
        sentry_add_breadcrumb("too old");
        sentry_clear_breadcrumbs();
        sentry_add_breadcrumb("before the crash " + _kind);
        sentry_log("log line before the crash");
        t_sent(function(_r) { global.T.crash_at = current_time + 1500; });
    });
}
function t_after_crash()
{
    var _o = t_options();
    _o.attach_log = true;
    t_ok(sentry_init(TEST_DSN, _o), "init");
    t_ok(sentry_crashed_last_run(), "crashed_last_run");
    t_sent(function(_r)
    {
        var _kind = global.T.kinds[global.T.round - 1], _e = t_events(_r);
        t_is(array_length(_e), 1, "one report");
        _e = array_length(_e) > 0 ? _e[0] : undefined;
        var _x = t_get(_e, "exception.values.0"), _frames = t_get(_x, "stacktrace.frames") ?? [];
        t_log(_kind + ": " + __sentry_text(t_get(_x, "type")) + " | " + __sentry_text(t_get(_x, "value")) + " | frames " + string(array_length(_frames)) + ", last: " + __sentry_text(t_get(_frames, "-1")));
        t_is(t_get(_e, "tags.kind"), _kind, "tag");
        t_is(t_get(_e, "level"), "fatal", "level");
        t_is(t_get(_e, "release"), "gmsentry-test@1.2.3", "release");
        t_is(t_get(_e, "environment"), "test", "environment");
        t_is(t_get(_e, "contexts.hero.weapon"), "bow", "context");
        t_is(t_get(_e, "contexts.runtime.name"), "GameMaker", "runtime");
        t_is(t_get(_e, "breadcrumbs.values.0.message"), "before the crash " + _kind, "breadcrumb");
        t_is(t_get(_x, "mechanism.handled"), false, "not handled");
        t_ok(array_length(_frames) > 0, "stack");
        var _log = "";
        var _f = t_files(_r);
        for (var _i = 0; _i < array_length(_f); _i++) if (_f[_i].filename == "log.txt") _log = _f[_i].text;
        t_ok(string_pos("log line before the crash", _log) > 0, "log");
        if (_kind == "gml") t_ok(array_length(_f) == 2, "picture and log: " + string(array_length(_f)));
        if (_kind == "gml") t_ok(string_pos("field_that_is_not_there", t_get(_x, "value") ?? "") > 0 || ((global.T.web || code_is_compiled()) && string_length(t_get(_x, "value") ?? "") > 5), "text of the error");   // native code and browsers don't name the field
        if (_kind == "gml" && code_is_compiled() && !global.T.web) t_ok((t_get(_x, "stacktrace.frames.0.lineno") ?? 0) > 0, "native code tells the line");
        if (_kind == "gml" && !global.T.web) t_is(t_get(_frames, "-1.function"), "sentry_test_crash", "function");
        var _s = t_events(_r, "session"), _states = "", _sid = "";
        for (var _i = 0; _i < array_length(_s); _i++) { if (_i == 0) _sid = _s[_i].sid; if (_s[_i].sid == _sid) _states += _s[_i].status + " "; }
        if (_kind == "js") t_is(t_get(_x, "type"), "TypeError", "type");
        t_is(_states, "ok crashed ", "the session crashed");
        t_next();
    });
}
