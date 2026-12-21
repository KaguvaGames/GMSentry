// GMSentry, internal: the reports that wait, sending them, sessions, and what happens in every frame. A game does not call anything in here.

/// "https://key@host/path/12" -> { url: "https://host/path/api/12/envelope/", key: "key" }, or undefined
function __sentry_parse_dsn(_t)
{
    if (!is_string(_t)) return undefined;
    _t = string_trim(_t);
    var _at = string_pos("://", _t);
    if (_at == 0) return undefined;
    var _how = string_lower(string_copy(_t, 1, _at - 1)), _rest = string_delete(_t, 1, _at + 2);
    if (_how != "https" && _how != "http") return undefined;
    _at = string_pos("@", _rest);
    if (_at < 2) return undefined;
    var _key = string_copy(_rest, 1, _at - 1), _where = string_delete(_rest, 1, _at);
    if (string_pos(":", _key) > 0) _key = string_copy(_key, 1, string_pos(":", _key) - 1);     // old DSNs had a secret here: never send it
    if (string_pos("?", _where) > 0) _where = string_copy(_where, 1, string_pos("?", _where) - 1);
    while (_where != "" && string_char_at(_where, string_length(_where)) == "/") _where = string_delete(_where, string_length(_where), 1);
    _at = string_last_pos("/", _where);
    if (_at < 2) return undefined;
    var _project = string_delete(_where, 1, _at), _host = string_copy(_where, 1, _at - 1);
    if (_key == "" || string_lettersdigits(_key) != _key || _project == "" || string_lettersdigits(_project) != _project || string_pos(" ", _host) > 0) return undefined;
    return { url: _how + "://" + _host + "/api/" + _project + "/envelope/", key: _key };
}

// ---------------------------------------------------------------------------------------------------------------------
// The queue: gmsentry/queue.json has the list, every report is a file of its own
// ---------------------------------------------------------------------------------------------------------------------

function __sentry_queue_read()
{
    var _list = __sentry_json_read(__sentry_file_read("gmsentry/queue.json")), _out = [];
    if (!is_array(_list)) return _out;
    for (var _i = 0; _i < array_length(_list); _i++)
    {
        var _q = _list[_i];
        // only names this library makes: the file could have been changed by somebody
        if (!is_struct(_q) || !is_string(_q[$ "file"]) || string_pos("gmsentry/report_", _q.file) != 1 || string_pos("..", _q.file) > 0) continue;
        array_push(_out, { file: _q.file, kind: __sentry_text(_q[$ "kind"]), at: __sentry_real(_q[$ "at"], 0), tries: __sentry_real(_q[$ "tries"], 0), report: __sentry_text(_q[$ "report"]), data: -1 });
    }
    return _out;
}

function __sentry_queue_load(_s)
{
    _s.queue = [];
    if (_s.consent != 1) return;
    var _list = __sentry_queue_read(), _now = __sentry_unix();
    for (var _i = 0; _i < array_length(_list); _i++)
    {
        var _q = _list[_i];
        if (!file_exists(_q.file)) continue;
        if (_now - _q.at > 2592000) { __sentry_delete(_q.file); continue; }     // 30 days: Sentry does not take older ones
        array_push(_s.queue, _q);
    }
    __sentry_queue_trim(_s);
    __sentry_orphans(_s.queue);
}

/// Deletes report files that no list knows any more: a game that was killed at the wrong moment leaves them. Browsers can't look for files
function __sentry_orphans(_keep)
{
    if (os_browser != browser_not_a_browser || !directory_exists("gmsentry")) return;
    var _gone = [], _f = file_find_first("gmsentry/report_*.envelope", fa_none);
    for (var _i = 0; _f != "" && _i < 5000; _i++)
    {
        var _known = false;
        for (var _k = 0; _k < array_length(_keep); _k++) if (_keep[_k].file == "gmsentry/" + _f) { _known = true; break; }
        if (!_known) array_push(_gone, "gmsentry/" + _f);
        _f = file_find_next();
    }
    file_find_close();
    for (var _i = 0; _i < array_length(_gone); _i++) file_delete(_gone[_i]);
}

function __sentry_queue_save(_s)
{
    var _list = [];
    for (var _i = 0; _i < array_length(_s.queue); _i++)
    {
        var _q = _s.queue[_i];
        if (_q.file != "") array_push(_list, { file: _q.file, kind: _q.kind, at: floor(_q.at), tries: _q.tries, report: _q.report });
    }
    if (array_length(_list) == 0) __sentry_delete("gmsentry/queue.json");
    else __sentry_file_write("gmsentry/queue.json", __sentry_json(_list));
}

/// _data: the envelope, ours from now on
function __sentry_queue_add(_s, _data, _kind, _report)
{
    var _q = { file: "", kind: _kind, at: __sentry_unix(), tries: 0, report: _report, data: _data };
    array_push(_s.queue, _q);
    __sentry_queue_trim(_s);
    if (_s.consent == 1) { __sentry_queue_keep(_s, _q); __sentry_queue_save(_s); }  // before the player's yes it stays in memory
}

/// Writes a report to the device
function __sentry_queue_keep(_s, _q)
{
    if (_q.file != "" || _q.data == -1) return;
    if (_s.web && buffer_get_size(_q.data) > 400000) return;    // the browser's storage is small: this one lives as long as the page
    var _name = "gmsentry/report_" + __sentry_uuid() + ".envelope";
    try { buffer_save(_q.data, _name); } catch (_e) { return; }
    if (!file_exists(_name)) return;
    _q.file = _name;
    if (!_s.web) { buffer_delete(_q.data); _q.data = -1; }      // browsers keep it at hand: the page may close at any moment
}
function __sentry_queue_keep_all(_s)
{
    var _new = _s.queue, _i = 0;
    __sentry_queue_load(_s);
    for (_i = 0; _i < array_length(_new); _i++) { __sentry_queue_keep(_s, _new[_i]); array_push(_s.queue, _new[_i]); }
    __sentry_queue_trim(_s);
    __sentry_queue_save(_s);
}

function __sentry_queue_trim(_s)
{
    // too many: sessions go first, then the oldest
    while (array_length(_s.queue) > _s.options.max_queue)
    {
        var _at = 0;
        for (var _i = 0; _i < array_length(_s.queue); _i++) if (_s.queue[_i].kind == "session" && (_s.sending == undefined || _s.sending.item != _s.queue[_i])) { _at = _i; break; }
        if (_s.sending != undefined && _s.sending.item == _s.queue[_at]) _at = min(_at + 1, array_length(_s.queue) - 1);
        __sentry_queue_drop(_s, _s.queue[_at]);
    }
}

function __sentry_queue_drop(_s, _q)
{
    for (var _i = 0; _i < array_length(_s.queue); _i++) if (_s.queue[_i] == _q) { array_delete(_s.queue, _i, 1); break; }
    if (_q.data != -1) { buffer_delete(_q.data); _q.data = -1; }
    __sentry_delete(_q.file);
    _q.file = "";
}

/// Deletes everything that was collected
function __sentry_forget(_s)
{
    while (array_length(_s.queue) > 0) __sentry_queue_drop(_s, _s.queue[0]);
    var _list = __sentry_queue_read();
    for (var _i = 0; _i < array_length(_list); _i++) __sentry_delete(_list[_i].file);
    __sentry_queue_save(_s);
    __sentry_orphans([]);
    _s.log = [];
    _s.tags = [];
    _s.contexts = [];
    _s.user = undefined;
    sentry_clear_breadcrumbs();
    __sentry_delete("gmsentry/log.txt");
    __sentry_delete("gmsentry/log_before.txt");
    __sentry_delete("gmsentry/session.json");
    if (!_s.native && !_s.web && directory_exists("gmsentry/native")) directory_destroy("gmsentry/native");
}

// ---------------------------------------------------------------------------------------------------------------------
// Sending: one report at a time, the oldest first
// ---------------------------------------------------------------------------------------------------------------------

function __sentry_queue_send(_s)
{
    if (_s.sending != undefined || !_s.enabled || _s.consent != 1 || array_length(_s.queue) == 0) return;
    var _now = get_timer() / 1000000, _q = undefined;
    if (_now < _s.wait_until) return;
    if (_s.busy && _s.web) _q = _s.queue[array_length(_s.queue) - 1];       // the page stops now: the newest is the crash
    else for (var _i = 0; _i < array_length(_s.queue); _i++) if (!__sentry_limited(_s, _s.queue[_i].kind, _now)) { _q = _s.queue[_i]; break; }
    if (_q == undefined) return;
    var _data = _q.data;
    if (_data == -1)
    {
        try { _data = buffer_load(_q.file); } catch (_e) { _data = -1; }
        if (_data < 0) { __sentry_queue_drop(_s, _q); __sentry_queue_save(_s); return; }
    }
    _s.sending = { item: _q, data: _q.data == -1 ? _data : -1, call: -1, since: _now };
    var _size = buffer_get_size(_data);
    if (_s.web)
    {
        // no headers of our own: then a browser needs no extra question to the server first
        var _url = _s.url + "?sentry_version=7&sentry_key=" + _s.key + "&sentry_client=gmsentry%2F" + SENTRY_VERSION;
        _s.sending.call = __sentry_web_send(_url, buffer_base64_encode(_data, 0, _size), _s.busy ? 1 : 0);
        return;
    }
    var _headers = ds_map_create();
    _headers[? "Content-Type"] = "application/x-sentry-envelope";
    _headers[? "X-Sentry-Auth"] = "Sentry sentry_version=7, sentry_key=" + _s.key + ", sentry_client=gmsentry/" + SENTRY_VERSION;
    _headers[? "User-Agent"] = "gmsentry/" + SENTRY_VERSION;
    buffer_seek(_data, buffer_seek_start, _size);
    _s.sending.call = http_request(_s.url, "POST", _headers, _data);
    ds_map_destroy(_headers);
}

function __sentry_http_async()
{
    var _s = global.__sentry;
    if (_s == undefined || _s.web || _s.sending == undefined || async_load[? "id"] != _s.sending.call) return;
    var _status = __sentry_real(async_load[? "status"], -1);
    if (_status == 1) return;
    var _code = __sentry_real(async_load[? "http_status"], 0), _limits = "", _after = "", _h = async_load[? "response_headers"];
    // a cut line or no server: Windows says 200 without text and a status below 0, Android 404 with status -1, Apple 0
    if (_status < 0)
    {
        var _t = async_load[? "result"];
        if (!is_string(_t) || _t == "" || _code == 0 || (_code == 404 && os_type == os_android)) _code = _code == 429 || _code >= 500 ? _code : 0;
    }
    if (ds_exists(_h, ds_type_map))
    {
        for (var _k = ds_map_find_first(_h); !is_undefined(_k); _k = ds_map_find_next(_h, _k))
        {
            var _low = string_lower(string(_k));
            if (_low == "x-sentry-rate-limits") _limits = string(_h[? _k]);
            else if (_low == "retry-after") _after = string(_h[? _k]);
        }
    }
    __sentry_answer(_s, _code, _limits, _after);
}

function __sentry_answer(_s, _code, _limits, _after)
{
    var _q = _s.sending.item, _now = get_timer() / 1000000;
    if (_s.sending.data != -1) buffer_delete(_s.sending.data);
    _s.sending = undefined;
    __sentry_say("answer " + string(_code) + " for " + _q.kind + " " + _q.report);
    __sentry_learn_limits(_s, _code, _limits, _after, _now);
    var _done = true, _ok = _code >= 200 && _code < 300;
    if (_code == 0 || _code == 408 || _code >= 500)
    {
        // no connection, or the server has a problem: later again, and later still if it stays like this
        _s.wait = clamp(_s.wait * 2, 5, 300);
        _s.wait_until = _now + _s.wait;
        if (_code != 0) _q.tries++;
        _done = _q.tries >= 10;
    }
    else _s.wait = 0;
    // 429 and other answers below 500: the server has seen the report and does not want it
    if (_done) __sentry_queue_drop(_s, _q);
    __sentry_queue_save(_s);
    if (_done && is_callable(_s.options.on_sent) && _q.report != "")
    {
        try { _s.options.on_sent(_q.report, _ok, _code); } catch (_e) { __sentry_say("on_sent failed: " + __sentry_text(_e)); }
    }
}

/// "60:error;transaction:key, 2700:default:organization": how many seconds not to send what
function __sentry_learn_limits(_s, _code, _limits, _after, _now)
{
    var _parts = _limits == "" ? [] : string_split(_limits, ",", true);
    for (var _i = 0; _i < array_length(_parts); _i++)
    {
        var _f = string_split(string_trim(_parts[_i]), ":"), _seconds = __sentry_digits_at(_f[0], 1);
        if (_seconds <= 0) _seconds = 60;
        array_push(_s.limits, { until: _now + min(_seconds, 86400), kinds: array_length(_f) > 1 && _f[1] != "" ? string_split(_f[1], ";", true) : [] });
    }
    if (_code == 429 && array_length(_parts) == 0)
    {
        var _seconds = __sentry_digits_at(_after, 1);
        array_push(_s.limits, { until: _now + (_seconds > 0 ? min(_seconds, 86400) : 60), kinds: [] });
    }
}

function __sentry_limited(_s, _kind, _now)
{
    for (var _i = array_length(_s.limits) - 1; _i >= 0; _i--)
    {
        var _l = _s.limits[_i];
        if (_l.until <= _now) { array_delete(_s.limits, _i, 1); continue; }
        if (array_length(_l.kinds) == 0) return true;
        for (var _k = 0; _k < array_length(_l.kinds); _k++) if (_l.kinds[_k] == _kind) return true;
    }
    return false;
}

// ---------------------------------------------------------------------------------------------------------------------
// Sessions: from sentry_init to the end of the game. No name and no number of the player or the device in them
// ---------------------------------------------------------------------------------------------------------------------

function __sentry_session_text(_x, _status)
{
    var _now = __sentry_unix(), _t = { sid: _x.sid, started: _x.started, status: _status, errors: _x.errors + (_status == "crashed" ? 1 : 0), seq: floor(_now * 1000), timestamp: __sentry_iso(_now),
        attrs: { release: _x.release, environment: _x.environment } };
    if (_status == "ok") _t.init = true;
    else if (_x.begin >= 0) _t.duration = max(0, _now - _x.begin);
    return __sentry_json(_t);
}

function __sentry_session_send(_s, _x, _status) { __sentry_queue_add(_s, __sentry_envelope("", "", "", [], __sentry_session_text(_x, _status)), "session", ""); }

function __sentry_session_begin(_s)
{
    if (!_s.options.sessions || _s.session != undefined) return;
    var _now = __sentry_unix();
    _s.session = { sid: __sentry_uuid(), started: __sentry_iso(_now), begin: _now, errors: 0, release: _s.options.release, environment: _s.options.environment };
    __sentry_session_send(_s, _s.session, "ok");
    if (!_s.web) __sentry_session_save(_s);
}
function __sentry_session_save(_s)
{
    _s.session.saved = _s.session.errors;
    __sentry_file_write("gmsentry/session.json", __sentry_json(_s.session));
}

function __sentry_session_finish(_s, _status)
{
    var _x = _s.session;
    if (_x == undefined) return;
    _s.session = undefined;
    if (_s.web) __sentry_web_goodbye("", "");
    __sentry_session_send(_s, _x, _status);
    __sentry_delete("gmsentry/session.json");
}

/// The session of the run before, when that run could not close it itself
function __sentry_session_old(_s, _dead, _was_away)
{
    var _x = __sentry_json_read(__sentry_file_read("gmsentry/session.json"));
    __sentry_delete("gmsentry/session.json");
    if (!is_struct(_x) || !is_string(_x[$ "sid"])) return;
    var _status = _was_away ? "exited" : "abnormal";
    for (var _i = 0; _i < array_length(_dead); _i++) if (_dead[_i] == _x.sid) _status = "crashed";
    if (_status == "crashed") _s.crashed = true;
    if (!_s.options.sessions) return;
    __sentry_session_send(_s, { sid: _x.sid, started: __sentry_text(_x[$ "started"]), begin: -1, errors: __sentry_real(_x[$ "errors"], 0), release: __sentry_text(_x[$ "release"]), environment: __sentry_text(_x[$ "environment"]) }, _status);
}

// ---------------------------------------------------------------------------------------------------------------------
// On and off, and every frame
// ---------------------------------------------------------------------------------------------------------------------

/// From here on GMSentry collects: the player said yes (or was not asked) and it is switched on
function __sentry_begin(_s)
{
    var _o = _s.options, _folder = game_save_id + "gmsentry/native", _dead = [];
    // without the crash catcher nobody knows how an app on a phone ended: most players just swipe it away
    var _away = !_o.native_crashes && (os_type == os_android || os_type == os_ios);
    if (file_exists("gmsentry/crashed.txt")) { _s.crashed = true; __sentry_delete("gmsentry/crashed.txt"); }
    __sentry_delete("gmsentry/log_before.txt");
    if (file_exists("gmsentry/log.txt")) file_rename("gmsentry/log.txt", "gmsentry/log_before.txt");
    if (_o.native_crashes)
    {
        if (!_s.web) { directory_create("gmsentry"); _away = __sentry_native_was_background(_folder) == 1; }
        var _r = __sentry_native_start(_folder, _o.hang_seconds * 1000);
        _s.native = _r == 0;
        if (!_s.native) __sentry_say("crashes outside GML are not caught here (" + __sentry_text(_r) + ")");
        else
        {
            _dead = __sentry_take_native(_s, true);
            if (array_length(_dead) > 0) _s.crashed = true;
            for (var _i = 0; _i < array_length(_s.crumbs); _i++) __sentry_native_breadcrumb(_s.crumbs[_i]);
        }
    }
    if (!_s.web) __sentry_session_old(_s, _dead, _away);
    __sentry_session_begin(_s);
    __sentry_scope_changed(_s);
}

/// Stops collecting. The session ends like a closed game
function __sentry_end(_s)
{
    __sentry_session_finish(_s, "exited");
    if (_s.native) { __sentry_native_stop(); _s.native = false; }
}

function __sentry_keep_object() { if (!instance_exists(obj_sentry)) instance_create_depth(0, 0, 0, obj_sentry); }

function __sentry_tick()
{
    var _s = global.__sentry;
    if (_s == undefined || _s.busy) return;
    __sentry_keep_object();
    var _now = get_timer() / 1000000;
    if (_s.native && _s.options.hang_seconds > 0 && _now >= _s.next_beat) { _s.next_beat = _now + 0.1; __sentry_native_beat(); }
    if (_s.sending != undefined)
    {
        if (_s.web)
        {
            var _a = __sentry_web_result(_s.sending.call);
            if (is_string(_a) && _a != "")
            {
                var _p = string_split(_a, "|");
                __sentry_answer(_s, __sentry_digits_at(_p[0], 1), array_length(_p) > 1 ? _p[1] : "", array_length(_p) > 2 ? _p[2] : "");
                if (global.__sentry != _s) return;
            }
        }
        // Apple's system tries for ever, and nobody hears about it
        if (_s.sending != undefined && _now - _s.sending.since > 60) __sentry_answer(_s, 0, "", "");
        if (global.__sentry != _s) return;      // on_sent called sentry_close
    }
    if (!_s.enabled || _s.consent == 0) return;
    if (_s.options.auto_breadcrumbs && room != _s.last_room)
    {
        if (room_exists(room)) sentry_add_breadcrumb("room " + room_get_name(room), "navigation", "info", undefined, "navigation");
        _s.last_room = room;
        __sentry_scope_changed(_s);
    }
    if (_s.consent != 1) return;
    __sentry_queue_send(_s);
    if (_now < _s.next_second) return;
    _s.next_second = _now + 1;
    if (_s.native && (_s.web || _s.options.hang_seconds > 0)) __sentry_take_native(_s, false);
    __sentry_scope_changed(_s);
    if (_s.log_dirty && _s.options.attach_log && !_s.web)
    {
        _s.log_dirty = false;
        __sentry_file_write("gmsentry/log.txt", string_join_ext("\n", _s.log));
    }
    if (_s.session != undefined)
    {
        if (_s.web) __sentry_web_goodbye(_s.url + "?sentry_version=7&sentry_key=" + _s.key + "&sentry_client=gmsentry%2F" + SENTRY_VERSION, "{}\n{\"type\":\"session\"}\n" + __sentry_session_text(_s.session, "exited") + "\n");
        else if (_s.session.saved != _s.session.errors) __sentry_session_save(_s);
    }
}
