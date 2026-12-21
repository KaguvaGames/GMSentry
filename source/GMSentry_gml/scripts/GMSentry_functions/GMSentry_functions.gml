// GMSentry: crash and error reports of a finished game, sent to a Sentry server (sentry.io or your own).
// By Kaguva Games. Not made by Sentry and not connected with it: "Sentry" is a trademark of Functional Software, Inc.
//
//     sentry_init("https://key@o1.ingest.sentry.io/123");      // the DSN of your project; nothing is sent before this line
//
// Every function is explained in docs/GUIDE.md.

#macro SENTRY_VERSION "1.0.0"

/// Why a function did nothing: sentry_get_last_error()
enum SentryError { None, NotReady, BadDsn, BadArgument, Off, NoConsent, Sampled, Repeated, TooMany, Dropped, Failed }

/// The settings of sentry_init. Change what you need: var _o = new SentryOptions(); _o.environment = "beta";
function SentryOptions() constructor
{
    release = "";               // "" = <project>@<version of the game>
    environment = "";           // "" = "development" when started from GameMaker, else "production"
    dist = "";                  // to tell builds of one release apart
    sample_rate = 1;            // 0.25 = send one report of four (crashes too)
    require_consent = false;    // true = nothing is written or sent until sentry_set_consent(true)
    catch_errors = true;        // GML errors that nobody caught (exception_unhandled_handler)
    crash_message = "The game has to close because of an error. A report was saved."; // shown to the player after such an error, "" = nothing
    exit_code = 1;              // of the game after such an error
    on_crash = undefined;       // function(exception, event_id): after such an error was saved. Save the player's game here
    native_crashes = true;      // crashes outside GML (not on every platform, see the guide)
    hang_seconds = 0;           // report a game that stood still this long (Windows, macOS, Linux), 0 = no
    sessions = true;            // how many game sessions end without a crash
    auto_breadcrumbs = true;    // a breadcrumb for each new room
    max_breadcrumbs = 100;
    attach_screenshot = false;  // a picture of the game with every uncaught GML error
    attach_log = false;         // the last lines of sentry_log with every report
    send_device_info = true;    // system, model, graphics card, screen. Never a name, an address or a number of the device
    hide_paths = true;          // C:\Users\<name>\... becomes C:\Users\~\... in everything that is sent
    before_send = undefined;    // function(event): return the event (changed or not), or undefined to drop it
    on_sent = undefined;        // function(event_id, ok, http_status): a report left the game, or was refused
    max_queue = 30;             // reports that wait on this device
    max_per_minute = 20;        // a game that fails in every step must not flood your project
    debug = false;              // tells in the output what happens
}

/// Starts GMSentry. True when it works
function sentry_init(_dsn, _options = undefined)
{
    if (global.__sentry != undefined) sentry_close();
    var _where = __sentry_parse_dsn(_dsn);
    if (_where == undefined) return __sentry_fail(SentryError.BadDsn, "this is not a DSN: it looks like https://key@host/number");
    var _o = new SentryOptions();
    if (is_struct(_options))
    {
        var _names = variable_struct_get_names(_o);
        for (var _i = 0; _i < array_length(_names); _i++)
        {
            var _v = _options[$ _names[_i]];
            if (!is_undefined(_v)) _o[$ _names[_i]] = _v;
        }
    }
    _o.release = string(_o.release);
    if (_o.release == "") _o.release = game_project_name + "@" + string(GM_version);
    _o.environment = string(_o.environment);
    if (_o.environment == "") _o.environment = GM_build_type == "run" ? "development" : "production";
    _o.dist = string(_o.dist);
    _o.sample_rate = clamp(__sentry_real(_o.sample_rate, 1), 0, 1);
    _o.max_breadcrumbs = clamp(floor(__sentry_real(_o.max_breadcrumbs, 100)), 0, 100);
    _o.max_queue = clamp(floor(__sentry_real(_o.max_queue, 30)), 1, 200);
    _o.max_per_minute = clamp(floor(__sentry_real(_o.max_per_minute, 20)), 1, 1000);
    _o.hang_seconds = max(0, __sentry_real(_o.hang_seconds, 0));

    var _s = {
        options: _o, url: _where.url, key: _where.key, web: os_browser != browser_not_a_browser, enabled: true, consent: 1,
        crumbs: [], tags: [], contexts: [], user: undefined, attachments: [], log: [], log_dirty: false,
        session: undefined, queue: [], sending: undefined, wait_until: 0, wait: 0, limits: [],
        minute: [], seen: [], native: false, crashed: false, last_id: "", last_room: -1, next_second: 0, next_beat: 0,
        started: 0, timer: undefined, device: undefined, busy: false
    };
    global.__sentry = _s;
    global.__sentry_error = SentryError.None;
    global.__sentry_problem = "";
    _s.started = __sentry_unix();
    _s.device = _o.send_device_info ? __sentry_device() : [];
    if (_o.require_consent)
    {
        var _kept = __sentry_file_read("gmsentry/consent.json");
        _s.consent = _kept == "yes" ? 1 : (_kept == "no" ? 0 : -1);
    }
    __sentry_queue_load(_s);
    if (_s.consent == 1) __sentry_begin(_s);
    if (_o.catch_errors) exception_unhandled_handler(__sentry_unhandled);
    _s.timer = time_source_create(time_source_global, 1, time_source_units_frames, __sentry_tick, [], -1);
    time_source_start(_s.timer);
    __sentry_keep_object();
    __sentry_say("started, " + _o.release + " " + _o.environment);
    return true;
}

/// Stops GMSentry and closes the session. Reports that were not sent yet stay on the device for the next start
function sentry_close()
{
    var _s = global.__sentry;
    if (_s == undefined) return;
    __sentry_end(_s);
    if (_s.sending != undefined && _s.sending.data != -1) buffer_delete(_s.sending.data);
    for (var _i = 0; _i < array_length(_s.queue); _i++) if (_s.queue[_i].data != -1) buffer_delete(_s.queue[_i].data);
    for (var _i = 0; _i < array_length(_s.attachments); _i++) __sentry_attachment_free(_s.attachments[_i]);
    time_source_destroy(_s.timer);
    if (_s.options.catch_errors) exception_unhandled_handler(undefined);
    if (file_exists("gmsentry/log.txt")) file_delete("gmsentry/log.txt");
    global.__sentry = undefined;
    with (obj_sentry) instance_destroy();
}

function sentry_is_ready() { return global.__sentry != undefined; }
function sentry_get_version() { return SENTRY_VERSION; }

/// What the last function that did nothing had to say: a SentryError, and a sentence for you
function sentry_get_last_error() { return global.__sentry_error; }
function sentry_get_last_error_text() { return global.__sentry_problem; }

// ---------------------------------------------------------------------------------------------------------------------
// Switches
// ---------------------------------------------------------------------------------------------------------------------

/// The off switch: false = collects nothing and sends nothing, until true. What waits stays on the device. Not remembered
function sentry_set_enabled(_on)
{
    var _s = global.__sentry;
    if (_s == undefined) return __sentry_fail(SentryError.NotReady, "call sentry_init first");
    _on = bool(_on);
    if (_on == _s.enabled) return true;
    if (!_on) __sentry_end(_s);
    _s.enabled = _on;
    if (_on && _s.consent == 1) __sentry_begin(_s);
    return true;
}
function sentry_is_enabled() { return global.__sentry != undefined && global.__sentry.enabled; }

/// The player's answer, for options.require_consent. It is remembered. false also deletes everything that waits on the device
function sentry_set_consent(_yes)
{
    var _s = global.__sentry;
    if (_s == undefined) return __sentry_fail(SentryError.NotReady, "call sentry_init first");
    if (!_s.options.require_consent) return __sentry_fail(SentryError.BadArgument, "set require_consent in the options first");
    var _new = bool(_yes) ? 1 : 0, _old = _s.consent;
    __sentry_file_write("gmsentry/consent.json", _new == 1 ? "yes" : "no");
    if (_new == _old) return true;
    if (_new == 0)
    {
        __sentry_end(_s);
        _s.consent = 0;
        __sentry_forget(_s);
        return true;
    }
    _s.consent = 1;
    __sentry_queue_keep_all(_s);
    if (_s.enabled) __sentry_begin(_s);
    return true;
}

/// 1 = yes (or not asked for), 0 = no, -1 = the player has not decided
function sentry_get_consent() { return global.__sentry == undefined ? -1 : global.__sentry.consent; }

/// Deletes everything GMSentry keeps on this device: reports that wait, breadcrumbs, tags, the user, the log, the answer about consent.
/// Works before sentry_init too
function sentry_delete_data()
{
    var _s = global.__sentry;
    if (_s != undefined)
    {
        if (_s.options.require_consent) { __sentry_end(_s); _s.consent = -1; }
        __sentry_forget(_s);
        __sentry_scope_changed(_s);
    }
    else
    {
        var _list = __sentry_queue_read();
        for (var _i = 0; _i < array_length(_list); _i++) __sentry_delete(_list[_i].file);
        __sentry_orphans([]);
        __sentry_delete("gmsentry/queue.json");
        __sentry_delete("gmsentry/session.json");
        __sentry_delete("gmsentry/log.txt");
        __sentry_delete("gmsentry/log_before.txt");
        if (os_browser == browser_not_a_browser && directory_exists("gmsentry/native")) directory_destroy("gmsentry/native");
    }
    __sentry_delete("gmsentry/crashed.txt");
    __sentry_delete("gmsentry/consent.json");
}

// ---------------------------------------------------------------------------------------------------------------------
// Reports. All of them return the report's id (32 hex digits), or "" (then see sentry_get_last_error)
// ---------------------------------------------------------------------------------------------------------------------

/// An error you caught: try { ... } catch (_e) { sentry_capture_exception(_e); }
/// _hint, for all reports: { level, tags, extra, fingerprint, screenshot, log, attachments }
function sentry_capture_exception(_exception, _hint = undefined)
{
    return __sentry_capture(__sentry_event_from_exception(_exception, true), _hint, "error");
}

/// A sentence of your own. _level: "debug", "info", "warning", "error" or "fatal"
function sentry_capture_message(_text, _level = "info", _hint = undefined)
{
    if (!__sentry_level_ok(_level)) { __sentry_fail(SentryError.BadArgument, "level must be debug, info, warning, error or fatal"); return ""; }
    var _event = { message: { formatted: string(_text) }, level: _level };
    if (is_struct(_hint) && _hint[$ "stack"] == true)
    {
        var _frames = __sentry_frames(debug_get_callstack(), 1);
        if (array_length(_frames) > 0) _event.threads = { values: [ { crashed: false, current: true, stacktrace: { frames: _frames } } ] };
    }
    return __sentry_capture(_event, _hint, "error");
}

/// Any event in Sentry's own format (develop.sentry.dev/sdk/data-model/event-payloads). GMSentry adds what is missing
function sentry_capture_event(_event, _hint = undefined)
{
    if (!is_struct(_event)) { __sentry_fail(SentryError.BadArgument, "the event must be a struct"); return ""; }
    return __sentry_capture(variable_clone(_event), _hint, "error");
}

/// What a player wrote ("User Feedback" in Sentry). Give name and e-mail only if the player typed them for this
function sentry_capture_feedback(_text, _name = "", _email = "", _event_id = "")
{
    if (string_trim(string(_text)) == "") { __sentry_fail(SentryError.BadArgument, "the text is empty"); return ""; }
    var _f = { message: string(_text) };
    if (_name != "") _f.name = string(_name);
    if (_email != "") _f.contact_email = string(_email);
    if (_event_id != "") _f.associated_event_id = string(_event_id);
    return __sentry_capture({ level: "info", contexts: { feedback: _f } }, undefined, "feedback");
}

function sentry_get_last_event_id() { return global.__sentry == undefined ? "" : global.__sentry.last_id; }

/// True when the run before this one ended in a crash
function sentry_crashed_last_run() { return global.__sentry != undefined && global.__sentry.crashed; }

// ---------------------------------------------------------------------------------------------------------------------
// What every later report knows
// ---------------------------------------------------------------------------------------------------------------------

/// Something that happened, for the trail that leads to an error. _data: a struct
function sentry_add_breadcrumb(_message, _category = "game", _level = "info", _data = undefined, _type = "default")
{
    var _s = global.__sentry;
    if (_s == undefined || !_s.enabled || _s.consent == 0 || _s.options.max_breadcrumbs == 0) return;
    var _b = { timestamp: __sentry_iso(__sentry_unix()), type: string(_type), category: string(_category), level: __sentry_level_ok(_level) ? _level : "info", message: string(_message) };
    if (is_struct(_data)) _b.data = variable_clone(_data);
    var _text = __sentry_json(_b);
    array_push(_s.crumbs, _text);
    while (array_length(_s.crumbs) > _s.options.max_breadcrumbs) array_delete(_s.crumbs, 0, 1);
    if (_s.native) __sentry_native_breadcrumb(_text);
}

function sentry_clear_breadcrumbs()
{
    var _s = global.__sentry;
    if (_s == undefined) return;
    _s.crumbs = [];
    if (_s.native) __sentry_native_clear_breadcrumbs();
}

/// A tag to search and filter by in Sentry: sentry_set_tag("level", "forest"). undefined removes it
function sentry_set_tag(_name, _value)
{
    var _s = global.__sentry;
    if (_s == undefined) return __sentry_fail(SentryError.NotReady, "call sentry_init first");
    _name = string_replace_all(string_replace_all(string_copy(string(_name), 1, 32), " ", "_"), "\n", "_");
    if (_name == "") return __sentry_fail(SentryError.BadArgument, "a tag needs a name");
    var _text = is_undefined(_value) ? undefined : string_copy(string_replace_all(__sentry_text(_value), "\n", " "), 1, 200);
    if (__sentry_pair_set(_s.tags, _name, _text)) __sentry_scope_changed(_s);
    return true;
}
function sentry_remove_tag(_name) { return sentry_set_tag(_name, undefined); }

/// A block of details, shown under its name: sentry_set_context("hero", { health: 3, weapon: "bow" }). undefined removes it
function sentry_set_context(_name, _struct)
{
    var _s = global.__sentry;
    if (_s == undefined) return __sentry_fail(SentryError.NotReady, "call sentry_init first");
    if (string(_name) == "" || !(is_struct(_struct) || is_undefined(_struct))) return __sentry_fail(SentryError.BadArgument, "a context needs a name and a struct");
    __sentry_pair_set(_s.contexts, string(_name), is_undefined(_struct) ? undefined : variable_clone(_struct));
    __sentry_scope_changed(_s);
    return true;
}
function sentry_remove_context(_name) { return sentry_set_context(_name, undefined); }

/// Who plays. Nobody by default: this is personal data, so set it only when your players know about it. _data: more fields, a struct
function sentry_set_user(_id, _username = "", _email = "", _data = undefined)
{
    var _s = global.__sentry;
    if (_s == undefined) return __sentry_fail(SentryError.NotReady, "call sentry_init first");
    var _u = [];
    if (string(_id) != "") array_push(_u, ["id", __sentry_text(_id)]);
    if (_username != "") array_push(_u, ["username", string(_username)]);
    if (_email != "") array_push(_u, ["email", string(_email)]);
    if (is_struct(_data)) array_push(_u, ["data", variable_clone(_data)]);
    _s.user = array_length(_u) > 0 ? { __pairs: _u } : undefined;
    __sentry_scope_changed(_s);
    return true;
}
function sentry_clear_user()
{
    if (global.__sentry == undefined) return;
    global.__sentry.user = undefined;
    __sentry_scope_changed(global.__sentry);
}

/// Goes with every later report. _source: the path of a file (read when a report is made) or a buffer (copied now)
function sentry_add_attachment(_name, _source, _type = "application/octet-stream")
{
    var _s = global.__sentry;
    if (_s == undefined) return __sentry_fail(SentryError.NotReady, "call sentry_init first");
    var _a = __sentry_attachment(_name, _source, _type);
    if (_a == undefined) return __sentry_fail(SentryError.BadArgument, "an attachment needs a name, and a path or a buffer");
    sentry_remove_attachment(_name);
    array_push(_s.attachments, _a);
    return true;
}
function sentry_remove_attachment(_name)
{
    var _s = global.__sentry;
    if (_s == undefined) return;
    for (var _i = array_length(_s.attachments) - 1; _i >= 0; _i--) if (_s.attachments[_i].name == string(_name))
    {
        __sentry_attachment_free(_s.attachments[_i]);
        array_delete(_s.attachments, _i, 1);
    }
}

/// A line for the log file that goes with reports (options.attach_log, or { log: true } in the hint). Also written to the output
function sentry_log(_text)
{
    _text = __sentry_text(_text);
    show_debug_message(_text);
    var _s = global.__sentry;
    if (_s == undefined || !_s.enabled || _s.consent == 0) return;
    array_push(_s.log, __sentry_iso(__sentry_unix()) + "  " + string_copy(_text, 1, 2000));
    if (array_length(_s.log) > 300) array_delete(_s.log, 0, 1);
    _s.log_dirty = true;
}

// ---------------------------------------------------------------------------------------------------------------------
// Sending
// ---------------------------------------------------------------------------------------------------------------------

/// How many reports wait on this device or are on their way. A loading screen can wait for 0, but never for ever
function sentry_get_pending() { return global.__sentry == undefined ? 0 : array_length(global.__sentry.queue); }

/// Tries again now, also when the last try failed a moment ago (not when Sentry asked to wait)
function sentry_flush()
{
    var _s = global.__sentry;
    if (_s == undefined) return;
    _s.wait_until = 0;
    _s.wait = 0;
    __sentry_queue_send(_s);
}

/// True where crashes outside GML are caught right now
function sentry_catches_native_crashes() { return global.__sentry != undefined && global.__sentry.native && !global.__sentry.web; }

/// Crashes the game on purpose, to try it out. _kind: "null", "abort", "illegal", "stack", "throw", "objc" (Apple), "java" (Android),
/// "gml" (an error in GML). In browsers all but "gml" raise an error in JavaScript
function sentry_test_crash(_kind = "null")
{
    if (_kind == "gml") { var _nothing = undefined; return _nothing.field_that_is_not_there; }
    __sentry_native_crash(_kind);
}

global.__sentry = undefined;
global.__sentry_error = SentryError.None;
global.__sentry_problem = "";
