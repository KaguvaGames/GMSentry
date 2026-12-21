// GMSentry, internal: how a report is put together. A game does not call anything in here.

/// The GML error nobody caught. GameMaker calls this, and then the game ends
function __sentry_unhandled(_exception)
{
    var _s = global.__sentry;
    if (_s == undefined) return 1;
    var _o = _s.options, _id = "";
    if (_s.busy) return _o.exit_code;   // an error while an error is written down
    _s.busy = true;
    try
    {
        var _event = _s.web ? __sentry_web_error(_exception) : undefined;
        _id = __sentry_capture(_event ?? __sentry_event_from_exception(_exception, false), { level: "fatal", screenshot: _o.attach_screenshot, crash: true }, "error");
        if (_s.session != undefined) __sentry_session_finish(_s, "crashed");    // the report did not take it along (sampled, dropped...)
        if (_s.consent == 1 && _s.enabled) __sentry_file_write("gmsentry/crashed.txt", "gml");     // for sentry_crashed_last_run
        if (_s.web) { __sentry_web_goodbye("", ""); __sentry_queue_send(_s); }
        // the runner of some systems ends with a crash of its own now: not a second report
        if (_s.native && !_s.web) { __sentry_native_stop(); _s.native = false; }
    }
    catch (_e) { show_debug_message("[GMSentry] could not save the report: " + __sentry_text(_e)); }
    show_debug_message(is_struct(_exception) && is_string(_exception[$ "longMessage"]) ? _exception.longMessage : __sentry_text(_exception));
    if (is_callable(_o.on_crash)) { try { _o.on_crash(_exception, _id); } catch (_e) { show_debug_message("[GMSentry] on_crash failed: " + __sentry_text(_e)); } }
    if (_o.crash_message != "") show_message(_o.crash_message);
    return _o.exit_code;
}

/// In browsers the handler gets an exception without its text. GMSentry.js has seen the real one a moment before
function __sentry_web_error(_exception)
{
    var _r = undefined;
    repeat (10) { var _t = __sentry_native_next(); if (!is_string(_t) || _t == "") break; _r = __sentry_json_read(_t); }
    if (!is_struct(_r)) return undefined;
    var _gml = _r[$ "gml"];
    if (is_struct(_gml))
    {
        _exception.message = _gml.text;
        _exception.longMessage = _gml.long_text;
        _exception.stacktrace = _gml.lines;
        return undefined;
    }
    return { level: "fatal", platform: "javascript", exception: _r.exception };
}

function __sentry_event_from_exception(_e, _handled)
{
    var _type = "GMLError", _text = "", _frames = [];
    if (is_struct(_e))
    {
        var _name = instanceof(_e), _message = _e[$ "message"];
        // GameMaker's own errors have a class too, called [[YYGMLException]] or so
        if (is_string(_name) && _name != "struct" && string_pos("Exception", _name) == 0 && string_pos("[[", _name) == 0) _type = _name;
        _text = is_undefined(_message) ? __sentry_text(_e) : __sentry_text(_message);
        var _stack = _e[$ "stacktrace"];
        if (is_array(_stack)) _frames = __sentry_frames(_stack, 0);
        if (_type == "GMLError") _type = __sentry_error_type(_text);
        // GameMaker writes the line of code itself only into longMessage: "gml_Object_... (line 5) -     var a = b;"
        var _long = _e[$ "longMessage"], _last = array_length(_frames) - 1;
        if (is_string(_long) && _last >= 0)
        {
            var _mark = "(line " + __sentry_text(_frames[_last][$ "lineno"]) + ") -", _at = string_pos(_mark, _long);
            if (_at > 0)
            {
                var _code = string_delete(_long, 1, _at + string_length(_mark) - 1), _end = string_pos("\n", _code);
                if (_end > 0) _code = string_copy(_code, 1, _end - 1);
                _code = string_trim(_code);
                if (_code != "") _frames[_last].context_line = _code;
            }
        }
    }
    else
    {
        _type = "Thrown";       // throw "a text";
        _text = __sentry_text(_e);
    }
    if (array_length(_frames) == 0) _frames = __sentry_frames(debug_get_callstack(), 2);
    var _value = { type: _type, value: __sentry_message(_text), mechanism: { type: "gml", handled: _handled } };
    if (array_length(_frames) > 0) _value.stacktrace = { frames: _frames };
    return { level: _handled ? "error" : "fatal", exception: { values: [_value] } };
}

/// GameMaker's message without the part that repeats the stack
function __sentry_message(_t)
{
    _t = string_replace_all(_t, "\r", "");
    var _at = string_pos("\n at gml_", _t);
    if (_at > 1) _t = string_copy(_t, 1, _at - 1);
    _t = string_trim(_t);
    return _t == "" ? "no message" : _t;
}

/// A short name for the title in Sentry
function __sentry_error_type(_t)
{
    static _known = [["not set before reading", "VariableNotSet"], ["out of range", "OutOfRange"], ["out of bounds", "OutOfRange"], ["undefined value", "UndefinedValue"],
        ["illegal undefined", "UndefinedValue"], ["ivide by zero", "DivideByZero"], ["unable to convert", "WrongType"], ["DoConv", "WrongType"], ["DoAdd", "WrongType"],
        ["incorrect type", "WrongType"], ["not a method", "NotAFunction"], ["not callable", "NotAFunction"], ["Unable to find", "NotFound"], ["does not exist", "NotFound"]];
    for (var _i = 0; _i < array_length(_known); _i++) if (string_pos(_known[_i][0], _t) > 0) return _known[_i][1];
    return "GMLError";
}

/// GameMaker's stack (newest call first) as Sentry's frames (newest call last)
function __sentry_frames(_stack, _skip)
{
    var _out = [];
    for (var _i = min(array_length(_stack), 100) - 1; _i >= _skip; _i--)
    {
        if (!is_string(_stack[_i])) continue;      // debug_get_callstack ends with a 0
        var _f = __sentry_frame(_stack[_i]);
        if (_f != undefined) array_push(_out, _f);
    }
    return _out;
}

/// "gml_Object_obj_hero_Step_0 (line 12)" or "gml_Script_hurt:12" -> { function: "obj_hero Step_0", filename: "objects/obj_hero/Step_0.gml", lineno: 12 }
function __sentry_frame(_t)
{
    _t = string_trim(_t);
    if (_t == "") return undefined;
    if (string_pos("function", _t) == 1 && string_pos("(", _t) > 0)     // browsers: "function _name(what it was given)"
    {
        _t = string_trim(string_copy(_t, 9, string_pos("(", _t) - 9));
        if (_t == "") _t = "anonymous";
    }
    var _line = 0, _name = _t, _at = string_pos(" (line ", _t);
    if (_at > 0)
    {
        _name = string_copy(_t, 1, _at - 1);
        _line = __sentry_digits_at(_t, _at + 7);
    }
    else
    {
        _at = string_last_pos(":", _t);
        if (_at > 1 && __sentry_digits_at(_t, _at + 1) > 0)
        {
            _line = __sentry_digits_at(_t, _at + 1);
            _name = string_copy(_t, 1, _at - 1);
        }
    }
    _name = string_trim(_name);
    var _f = { in_app: true, raw_function: _name }, _show = _name, _file = "";
    if (string_pos("gml_Object_", _name) == 1)
    {
        var _rest = string_delete(_name, 1, 11), _best = 0;
        static _events = ["_PreCreate_", "_Create_", "_Destroy_", "_CleanUp_", "_Alarm_", "_Step_", "_Collision_", "_Keyboard_", "_KeyPress_", "_KeyRelease_", "_Mouse_", "_Other_", "_Draw_", "_Gesture_", "_Trigger_"];
        for (var _i = 0; _i < array_length(_events); _i++) _best = max(_best, string_last_pos(_events[_i], _rest));
        if (_best > 1)
        {
            var _object = string_copy(_rest, 1, _best - 1), _event = string_delete(_rest, 1, _best);
            _show = _object + " " + _event;
            _file = "objects/" + _object + "/" + _event + ".gml";
        }
        else _show = _rest;
    }
    else if (string_pos("gml_Script_", _name) == 1) _show = string_delete(_name, 1, 11);
    else if (string_pos("gml_GlobalScript_", _name) == 1)
    {
        _show = string_delete(_name, 1, 17);
        _file = "scripts/" + _show + "/" + _show + ".gml";
    }
    else if (string_pos("gml_RoomCC_", _name) == 1) _show = string_delete(_name, 1, 11);
    else if (string_pos("gml_Room_", _name) == 1) _show = string_delete(_name, 1, 9);
    else _f.in_app = string_pos("gml_", _name) > 0;
    // functions inside others: "anon@120@scr_a" and "hit@Enemy@scr_enemies"
    var _parts = string_split(_show, "@", true);
    if (array_length(_parts) > 1)
    {
        var _script = _parts[array_length(_parts) - 1], _inner = _parts[0];
        if (string_pos("gml_Object_", _script) == 1)
        {
            var _o = __sentry_frame(_script);
            _file = _o[$ "filename"] ?? "";
            _script = _o[$ "function"];
        }
        else if (string_pos("gml_GlobalScript_", _script) == 1)
        {
            _script = string_delete(_script, 1, 17);
            _file = "scripts/" + _script + "/" + _script + ".gml";
        }
        else if (string_pos("gml_Script_", _script) == 1) _script = string_delete(_script, 1, 11);
        _show = (_inner == "anon" ? "function in " : _inner + " in ") + _script;
    }
    _f[$ "function"] = _show;
    if (_file != "") _f.filename = _file;
    if (_line > 0) _f.lineno = _line;
    return _f;
}
function __sentry_digits_at(_t, _at)
{
    var _n = "";
    while (string_length(_n) < 9 && _at <= string_length(_t) && string_digits(string_char_at(_t, _at)) != "") { _n += string_char_at(_t, _at); _at++; }
    return _n == "" ? 0 : real(_n);
}

/// What GMSentry says about itself. infer_ip: Sentry must not write down the player's address
function __sentry_sdk() { return { name: "kaguva.gamemaker", version: SENTRY_VERSION, settings: { infer_ip: "never" } }; }

/// Everything a report gets from the settings and from the calls before: added where the event has nothing of its own
function __sentry_fill(_s, _event)
{
    var _id = _event[$ "event_id"];
    _id = is_string(_id) ? string_lower(string_replace_all(_id, "-", "")) : "";
    _event.event_id = string_length(_id) == 32 ? _id : __sentry_uuid();
    if (is_undefined(_event[$ "timestamp"])) _event.timestamp = __sentry_iso(__sentry_unix());
    if (is_undefined(_event[$ "platform"])) _event.platform = "other";
    if (is_undefined(_event[$ "level"])) _event.level = "error";
    _event.sdk = __sentry_sdk();
    var _state = __sentry_state(_s);
    if (is_undefined(_event[$ "release"])) _event.release = _state.release;
    if (is_undefined(_event[$ "environment"])) _event.environment = _state.environment;
    if (is_undefined(_event[$ "dist"]) && _s.options.dist != "") _event.dist = _s.options.dist;
    if (is_undefined(_event[$ "user"]) && _state.user != undefined) _event.user = _state.user;
    _event.tags = { __pairs: __sentry_pairs_add(__sentry_pairs(_event[$ "tags"]), _state.tags.__pairs) };
    _event.contexts = { __pairs: __sentry_pairs_add(__sentry_pairs(_event[$ "contexts"]), _state.contexts.__pairs) };
    if (is_undefined(_event[$ "breadcrumbs"]) && array_length(_s.crumbs) > 0) _event.breadcrumbs = { __crumbs: true };
    return _event;
}

/// The settings and calls that belong to every report. Also what a native crash must know (as JSON)
function __sentry_state(_s)
{
    var _c = [];
    for (var _i = 0; _i < array_length(_s.contexts); _i++) array_push(_c, _s.contexts[_i]);
    __sentry_pairs_add(_c, _s.device);
    __sentry_pairs_add(_c, [
        ["app", { type: "app", app_name: game_display_name, app_version: string(GM_version), app_start_time: __sentry_iso(_s.started), build_type: code_is_compiled() ? "YYC" : "VM" }],
        ["runtime", { type: "runtime", name: "GameMaker", version: string(GM_runtime_version) }],
        ["game", { type: "default", room_name: room_exists(room) ? room_get_name(room) : "", frame_rate: fps, instances: instance_count, seconds_played: floor(__sentry_unix() - _s.started) }]
    ]);
    return { release: _s.options.release, environment: _s.options.environment, user: _s.user, tags: { __pairs: variable_clone(_s.tags) }, contexts: { __pairs: _c } };
}

/// Tells the crash catcher what it must know, because it can't ask GML while the game dies
function __sentry_scope_changed(_s)
{
    if (!_s.native || _s.web) return;
    var _state = __sentry_state(_s);
    _state.dist = _s.options.dist;
    _state.sid = _s.session == undefined ? "" : _s.session.sid;
    __sentry_native_scope(__sentry_json(_state));
}

/// Every report goes through here. Returns its id or ""
function __sentry_capture(_event, _hint, _category)
{
    var _s = global.__sentry;
    if (_s == undefined) { __sentry_fail(SentryError.NotReady, "call sentry_init first"); return ""; }
    if (!_s.enabled) { __sentry_fail(SentryError.Off, "switched off with sentry_set_enabled(false)"); return ""; }
    if (_s.consent == 0) { __sentry_fail(SentryError.NoConsent, "the player said no"); return ""; }
    var _h = is_struct(_hint) ? _hint : {}, _crash = _h[$ "crash"] == true, _now = __sentry_unix();
    if (__sentry_level_ok(_h[$ "level"])) _event.level = _h.level;
    var _errors = _category == "error";
    if (_errors && !_crash && _s.session != undefined && (_event[$ "level"] == "error" || _event[$ "level"] == "fatal")) _s.session.errors++;

    // not the same again and again, and not too many. A crash always goes through
    if (_errors && !_crash)
    {
        var _same = __sentry_fingerprint(_event);
        for (var _i = array_length(_s.seen) - 1; _i >= 0; _i--) if (_now - _s.seen[_i].at > 60 || _now < _s.seen[_i].at) array_delete(_s.seen, _i, 1);
        for (var _i = 0; _i < array_length(_s.seen); _i++) if (_s.seen[_i].key == _same) { __sentry_fail(SentryError.Repeated, "the same report was made less than a minute ago"); return ""; }
        array_push(_s.seen, { key: _same, at: _now });
    }
    for (var _i = array_length(_s.minute) - 1; _i >= 0; _i--) if (_now - _s.minute[_i] > 60 || _now < _s.minute[_i]) array_delete(_s.minute, _i, 1);
    if (!_crash && array_length(_s.minute) >= _s.options.max_per_minute) { __sentry_fail(SentryError.TooMany, "more than max_per_minute reports"); return ""; }
    if (_errors && !__sentry_sample(_s.options.sample_rate)) { __sentry_fail(SentryError.Sampled, "left out because of sample_rate"); return ""; }

    __sentry_fill(_s, _event);
    if (is_struct(_h[$ "tags"])) _event.tags.__pairs = __sentry_pairs_add(__sentry_pairs(_h.tags), _event.tags.__pairs);
    for (var _i = 0; _i < array_length(_event.tags.__pairs); _i++) _event.tags.__pairs[_i][1] = string_copy(__sentry_text(_event.tags.__pairs[_i][1]), 1, 200);
    if (is_struct(_h[$ "extra"])) _event.extra = _h.extra;
    if (is_array(_h[$ "fingerprint"])) _event.fingerprint = _h.fingerprint;
    if (_errors)
    {
        _event = __sentry_before_send(_s, _event);
        if (_event == undefined) return "";
    }

    // what goes with it
    var _items = [], _made = [];
    for (var _i = 0; _i < array_length(_s.attachments); _i++) array_push(_items, _s.attachments[_i]);
    if (is_array(_h[$ "attachments"])) for (var _i = 0; _i < array_length(_h.attachments); _i++)
    {
        var _a = _h.attachments[_i];
        if (!is_struct(_a)) continue;
        var _one = __sentry_attachment(_a[$ "name"] ?? "", _a[$ "source"] ?? "", _a[$ "type"] ?? "application/octet-stream");
        if (_one != undefined) { array_push(_items, _one); array_push(_made, _one); }
    }
    if ((_s.options.attach_log || _h[$ "log"] == true) && array_length(_s.log) > 0) array_push(_items, __sentry_log_item(string_join_ext("\n", _s.log)));
    if (_h[$ "screenshot"] == true)
    {
        var _png = -1;
        try { _png = __sentry_screenshot(); } catch (_e) { __sentry_say("no screenshot: " + __sentry_text(_e)); }
        if (_png != -1) { var _p = { name: "screenshot.png", type: "image/png", path: "", data: _png }; array_push(_items, _p); array_push(_made, _p); }
    }
    var _session = "";
    if (_crash && _s.session != undefined) { _session = __sentry_session_text(_s.session, "crashed"); _s.session = undefined; __sentry_delete("gmsentry/session.json"); }
    var _data = __sentry_envelope(_event.event_id, _errors ? "event" : "feedback", __sentry_event_json(_s, _event), _items, _session);
    for (var _i = 0; _i < array_length(_made); _i++) __sentry_attachment_free(_made[_i]);
    array_push(_s.minute, _now);
    if (_errors) _s.last_id = _event.event_id;
    __sentry_queue_add(_s, _data, _category, _event.event_id);
    __sentry_say("report " + _event.event_id);
    return _event.event_id;
}

function __sentry_log_item(_text) { return { name: "log.txt", type: "text/plain", path: "", data: -1, text: _text }; }

function __sentry_sample(_rate)
{
    if (_rate >= 1) return true;
    if (_rate <= 0) return false;
    // from a random id, so the game's own random numbers stay as they are
    var _id = __sentry_uuid(), _v = 0;
    for (var _i = 1; _i <= 6; _i++) _v = _v * 16 + string_pos(string_char_at(_id, _i), "0123456789abcdef") - 1;
    return _v / 16777216 < _rate;
}

function __sentry_fingerprint(_event)
{
    var _x = _event[$ "exception"], _t = "";
    if (is_struct(_x) && is_array(_x[$ "values"]) && array_length(_x.values) > 0)
    {
        var _v = _x.values[array_length(_x.values) - 1], _st = _v[$ "stacktrace"];
        _t = __sentry_text(_v[$ "type"]) + "|";
        if (is_struct(_st) && is_array(_st[$ "frames"]) && array_length(_st.frames) > 0)
        {
            var _f = _st.frames[array_length(_st.frames) - 1];
            // a finished game has no line numbers in its stack: then the text tells errors apart
            return _t + __sentry_text(_f[$ "function"]) + ":" + (is_undefined(_f[$ "lineno"]) ? __sentry_text(_v[$ "value"]) : __sentry_text(_f.lineno));
        }
        return _t + __sentry_text(_v[$ "value"]);
    }
    return __sentry_json(_event[$ "message"]);
}

/// The game's own look at a report. It sees plain structs
function __sentry_before_send(_s, _event)
{
    var _f = _s.options.before_send;
    if (!is_callable(_f)) return _event;
    var _crumbs = _event[$ "breadcrumbs"], _id = _event.event_id, _back = undefined;
    _event.tags = __sentry_plain(_event.tags);
    _event.contexts = __sentry_plain(_event.contexts);
    if (is_struct(_event[$ "user"])) _event.user = __sentry_plain(_event.user);
    if (is_struct(_crumbs) && variable_struct_exists(_crumbs, "__crumbs"))
    {
        var _list = [];
        for (var _i = 0; _i < array_length(_s.crumbs); _i++) array_push(_list, json_parse(_s.crumbs[_i]));
        _event.breadcrumbs = { values: _list };
    }
    try { _back = _f(_event); }
    catch (_e) { __sentry_fail(SentryError.Failed, "before_send failed: " + __sentry_text(_e)); return undefined; }  // it was there to hide something: better no report
    if (!is_struct(_back)) { __sentry_fail(SentryError.Dropped, "before_send dropped it"); return undefined; }
    _back.event_id = _id;
    return _back;
}
function __sentry_plain(_v)
{
    if (!is_struct(_v) || !variable_struct_exists(_v, "__pairs")) return _v;
    var _out = {};
    for (var _i = 0; _i < array_length(_v.__pairs); _i++) _out[$ _v.__pairs[_i][0]] = __sentry_plain(_v.__pairs[_i][1]);
    return _out;
}

/// The breadcrumbs are JSON already
function __sentry_event_json(_s, _event)
{
    var _b = _event[$ "breadcrumbs"];
    if (!is_struct(_b) || !variable_struct_exists(_b, "__crumbs")) return __sentry_json(_event);
    variable_struct_remove(_event, "breadcrumbs");
    var _t = __sentry_json(_event);
    return string_copy(_t, 1, string_length(_t) - 1) + ",\"breadcrumbs\":{\"values\":[" + string_join_ext(",", _s.crumbs) + "]}}";
}

/// Sentry's envelope as a buffer: a line of JSON, then for every item a line of JSON and its bytes
function __sentry_envelope(_id, _type, _json, _attachments, _session)
{
    var _b = buffer_create(4096, buffer_grow, 1);
    buffer_write(_b, buffer_text, "{" + (_id == "" ? "" : "\"event_id\":\"" + _id + "\",") + "\"sdk\":{\"name\":\"kaguva.gamemaker\",\"version\":\"" + SENTRY_VERSION + "\"}}\n");
    if (_json != "") buffer_write(_b, buffer_text, "{\"type\":\"" + _type + "\",\"length\":" + string(string_byte_length(_json)) + ",\"content_type\":\"application/json\"}\n" + _json + "\n");
    if (_session != "") buffer_write(_b, buffer_text, "{\"type\":\"session\",\"length\":" + string(string_byte_length(_session)) + "}\n" + _session + "\n");
    for (var _i = 0; _i < array_length(_attachments); _i++)
    {
        var _a = _attachments[_i], _data = _a.data, _loaded = false, _size = 0;
        if (variable_struct_exists(_a, "text"))
        {
            var _clean = "", _rows = string_split(_a.text, "\n");
            for (var _k = 0; _k < array_length(_rows); _k++) _rows[_k] = __sentry_clean(_rows[_k]);
            _clean = string_join_ext("\n", _rows);
            _data = buffer_create(string_byte_length(_clean) + 1, buffer_grow, 1);
            buffer_write(_data, buffer_text, _clean);
            _size = buffer_tell(_data);
            _loaded = true;
        }
        else if (_data == -1)
        {
            if (!file_exists(_a.path)) continue;
            try { _data = buffer_load(_a.path); } catch (_e) { continue; }
            if (_data < 0) continue;
            _size = buffer_get_size(_data);
            _loaded = true;
        }
        else _size = buffer_get_size(_data);
        if (_size <= 20971520)   // Sentry takes 20 MB
        {
            buffer_write(_b, buffer_text, "{\"type\":\"attachment\",\"length\":" + string(_size) + ",\"filename\":" + __sentry_json(_a.name) + ",\"content_type\":" + __sentry_json(_a.type) + "}\n");
            var _at = buffer_tell(_b);
            if (buffer_get_size(_b) < _at + _size + 1) buffer_resize(_b, _at + _size + 1);
            buffer_copy(_data, 0, _size, _b, _at);
            buffer_seek(_b, buffer_seek_start, _at + _size);
            buffer_write(_b, buffer_text, "\n");
        }
        if (_loaded) buffer_delete(_data);
    }
    // exactly as long as what is in it
    var _n = buffer_tell(_b), _out = buffer_create(_n, buffer_fixed, 1);
    buffer_copy(_b, 0, _n, _out, 0);
    buffer_delete(_b);
    return _out;
}

// ---------------------------------------------------------------------------------------------------------------------
// Reports of the crash catcher
// ---------------------------------------------------------------------------------------------------------------------

/// Takes what the native part (or the browser) left. _start: at sentry_init, so these are crashes of the run before.
/// Returns the sessions that crashed
function __sentry_take_native(_s, _start)
{
    var _dead = [];
    repeat (20)
    {
        var _where = __sentry_native_next(), _json = "";
        if (!is_string(_where) || _where == "") break;
        if (_s.web) _json = _where;
        else
        {
            var _path = string_replace(_where, game_save_id, "");
            _json = __sentry_envelope_event(_path);
            file_delete(_path);
            if (file_exists(_path)) break;  // it would come again and again
        }
        var _event = __sentry_json_read(_json);
        if (!is_struct(_event)) { __sentry_say("a report of the crash catcher is damaged"); continue; }
        if (is_struct(_event[$ "gml"]))
        {
            __sentry_capture(__sentry_event_from_exception({ message: _event.gml.text, longMessage: _event.gml.long_text, stacktrace: _event.gml.lines }, false), { level: "error" }, "error");
            continue;
        }
        try
        {
            var _sid = __sentry_native_event(_s, _event, _start);
            if (_sid != "") array_push(_dead, _sid);
        }
        catch (_e) { __sentry_say("a report of the crash catcher was not readable: " + __sentry_text(_e)); }
    }
    return _dead;
}

/// The JSON of the event in an envelope file
function __sentry_envelope_event(_path)
{
    if (!file_exists(_path)) return "";
    var _b = -1, _out = "";
    try
    {
        _b = buffer_load(_path);
        var _size = buffer_get_size(_b), _at = 0;
        for (var _part = 0; _part < 50 && _at < _size; _part++)
        {
            var _end = _at;
            while (_end < _size && buffer_peek(_b, _end, buffer_u8) != 10) _end++;
            var _line = __sentry_buffer_text(_b, _at, _end - _at);
            _at = _end + 1;
            if (_part == 0) continue;       // the head of the envelope
            var _head = __sentry_json_read(_line);
            if (!is_struct(_head)) break;
            var _n = __sentry_real(_head[$ "length"], -1);
            if (_n < 0) { _n = 0; while (_at + _n < _size && buffer_peek(_b, _at + _n, buffer_u8) != 10) _n++; }
            if (_at + _n > _size) break;
            if (_head[$ "type"] == "event") { _out = __sentry_buffer_text(_b, _at, _n); break; }
            _at += _n + 1;
        }
    }
    catch (_e) { _out = ""; }
    if (_b >= 0) buffer_delete(_b);
    return _out;
}

/// One report of the crash catcher: adds what the game knew at that moment, and queues it. Returns the session it ended
function __sentry_native_event(_s, _event, _start)
{
    var _extra = _event[$ "extra"], _state = undefined, _note = undefined;
    if (is_struct(_extra))
    {
        _state = __sentry_json_read(_extra[$ "gmsentry"]);
        _note = _extra[$ "nsexception"];
        variable_struct_remove(_extra, "gmsentry");
        variable_struct_remove(_extra, "nsexception");
        if (variable_struct_names_count(_extra) == 0) variable_struct_remove(_event, "extra");
    }
    var _values = is_struct(_event[$ "exception"]) ? _event.exception[$ "values"] : undefined, _hang = false;
    if (is_array(_values) && array_length(_values) > 0)
    {
        var _last = _values[array_length(_values) - 1], _m = _last[$ "mechanism"];
        _hang = is_struct(_m) && string_pos("hang", string_lower(__sentry_text(_m[$ "type"]))) > 0;
        if (is_string(_note))
        {
            var _at = string_pos(": ", _note);
            _last.type = _at > 1 ? string_copy(_note, 1, _at - 1) : "NSException";
            _last.value = _at > 1 ? string_delete(_note, 1, _at + 1) : _note;
        }
    }
    var _js = _event[$ "platform"] == "javascript";
    if (_js)    // of this run: everything else is at hand
    {
        variable_struct_remove(_event, "extra");
        variable_struct_remove(_event, "breadcrumbs");
        if (_s.session != undefined) _s.session.errors++;
    }
    else        // of the run that crashed
    {
        _event.level = _hang ? "error" : "fatal";
        variable_struct_remove(_event, "release");
        variable_struct_remove(_event, "environment");
        if (is_struct(_state))
        {
            _event.release = _state[$ "release"] ?? _s.options.release;
            _event.environment = _state[$ "environment"] ?? _s.options.environment;
            if (is_string(_state[$ "dist"]) && _state.dist != "") _event.dist = _state.dist;
            if (is_struct(_state[$ "user"])) _event.user = _state.user;
            _event.tags = _state[$ "tags"];
            _event.contexts = { __pairs: __sentry_pairs_add(__sentry_pairs(_event[$ "contexts"]), __sentry_pairs(_state[$ "contexts"])) };
        }
        var _list = is_struct(_event[$ "breadcrumbs"]) ? _event.breadcrumbs[$ "values"] : _event[$ "breadcrumbs"], _crumbs = [];
        if (is_array(_list)) for (var _i = 0; _i < array_length(_list); _i++)
        {
            var _t = is_struct(_list[_i]) ? _list[_i][$ "message"] : undefined;
            if (_t == "clear") { _crumbs = []; continue; }
            var _one = __sentry_json_read(_t);
            if (is_struct(_one)) array_push(_crumbs, _one);
        }
        while (array_length(_crumbs) > _s.options.max_breadcrumbs) array_delete(_crumbs, 0, 1);
        _event.breadcrumbs = { values: _crumbs };
        // the names of the program's files are enough, without their folders
        var _images = is_struct(_event[$ "debug_meta"]) ? _event.debug_meta[$ "images"] : undefined;
        if (_s.options.hide_paths && is_array(_images)) for (var _i = 0; _i < array_length(_images); _i++) if (is_string(_images[_i][$ "code_file"])) _images[_i].code_file = filename_name(string_replace_all(_images[_i].code_file, "\\", "/"));
    }
    var _sid = is_struct(_state) && !_hang && !_js ? (_state[$ "sid"] ?? "") : "";
    if (!__sentry_sample(_s.options.sample_rate)) return _sid;
    __sentry_fill(_s, _event);
    _event = __sentry_before_send(_s, _event);
    if (_event == undefined) return _sid;
    var _items = [];
    if (_s.options.attach_log)
    {
        var _log = _start ? __sentry_file_read("gmsentry/log_before.txt") : string_join_ext("\n", _s.log);
        if (_log != "") array_push(_items, __sentry_log_item(_log));
    }
    _s.last_id = _event.event_id;
    __sentry_queue_add(_s, __sentry_envelope(_event.event_id, "event", __sentry_event_json(_s, _event), _items, ""), "error", _event.event_id);
    return _sid;
}
