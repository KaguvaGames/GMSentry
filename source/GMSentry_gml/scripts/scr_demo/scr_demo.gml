// The demo: one page with a button for everything GMSentry does.
// Put the DSN of your project here. As it is, the demo talks to the pretend server of this repo (python test_server/pretend_sentry.py),
// and what it got is shown at http://127.0.0.1:18990
#macro DEMO_DSN "http://testkey@127.0.0.1:18990/42"

#macro DEMO_BACK #F1EEF7
#macro DEMO_CARD #FFFFFF
#macro DEMO_INK #241B36
#macro DEMO_SOFT #6B6180
#macro DEMO_VIOLET #5B3FA8
#macro DEMO_TEAL #127C8A
#macro DEMO_RED #B3372B
#macro DEMO_GREY #55506A

/// A switch from the command line (-name), the page's address (?name=1), an environment variable (GMSENTRY_NAME=1) or the
/// included file demo_switches.txt ("name=1")
function demo_switch(_name)
{
    if (ui_has_switch(_name)) return true;
    if (os_browser == browser_not_a_browser && environment_get_variable("GMSENTRY_" + string_upper(_name)) == "1") return true;
    if (!file_exists("demo_switches.txt")) return false;
    var _f = file_text_open_read("demo_switches.txt"), _t = file_text_read_string(_f);
    file_text_close(_f);
    return string_pos(_name + "=1", _t) > 0;
}

function demo_create()
{
    global.ui_press = "";
    if (demo_switch("autotest")) { room_goto(rm_test); return; }
    lines = [];
    last_id = "";
    coins = 3;
    clicks = demo_switch("clicks");
    clicked = 0;
    click_at = current_time + 1500;
    rects = demo_switch("rects");   // tells once where the buttons are, for tests that use a real mouse
    var _o = new SentryOptions();
    _o.attach_log = true;
    _o.attach_screenshot = true;
    if (clicks) _o.crash_message = "";      // nobody is there to close the box
    _o.on_crash = function(_exception, _event_id) { show_debug_message("The game can save itself here. Report " + _event_id); };
    _o.on_sent = function(_event_id, _ok, _status) { with (obj_demo) demo_say((_ok ? "Sent: " : "Refused (" + string(_status) + "): ") + string_copy(_event_id, 1, 8)); };
    if (!sentry_init(DEMO_DSN, _o)) { demo_say(sentry_get_last_error_text()); return; }
    demo_say(sentry_crashed_last_run() ? "The last run crashed. Its report is on its way" : "Ready. The last run did not crash");
    sentry_set_tag("level", "meadow");
    sentry_set_context("hero", { weapon: "bow", arrows: 12 });
    sentry_log("The demo started");
}

function demo_say(_text)
{
    array_insert(lines, 0, _text);
    if (array_length(lines) > 7) array_resize(lines, 7);
    show_debug_message("[GMSentry demo] " + _text);
}

/// Tells how a report went
function demo_result(_what, _id)
{
    if (_id == "") demo_say(_what + ": " + sentry_get_last_error_text());
    else { last_id = _id; demo_say(_what + ": report " + string_copy(_id, 1, 8)); }
}

/// The mistake for the button "Error in GML, caught"
function demo_buy_sword(_coins)
{
    var _shop = ["bow", "shield"];
    return _shop[_coins];
}

function demo_actions()
{
    return [
        ["Message", DEMO_VIOLET, function() { demo_result("Message", sentry_capture_message("The player opened the demo's message button", "info")); }],
        ["Error, caught", DEMO_VIOLET, function() { try { demo_buy_sword(coins); } catch (_e) { demo_result("Error", sentry_capture_exception(_e)); } }],
        ["With a picture", DEMO_VIOLET, function() { demo_result("Picture", sentry_capture_message("Something looks odd", "warning", { screenshot: true })); }],
        ["Player feedback", DEMO_VIOLET, function() { demo_result("Feedback", sentry_capture_feedback("The jump feels too heavy", "", "", last_id)); }],
        ["Breadcrumb", DEMO_TEAL, function() { coins++; sentry_add_breadcrumb("found a coin", "game", "info", { coins: coins }); sentry_log("coins: " + string(coins)); demo_say("Breadcrumb: found a coin (" + string(coins) + ")"); coins = min(coins, 9); }],
        ["Set the player", DEMO_TEAL, function() { sentry_set_user("player-1", "Ann"); demo_say("Later reports say: player-1, Ann"); }],
        ["Forget the player", DEMO_TEAL, function() { sentry_clear_user(); demo_say("Later reports name nobody"); }],
        ["Delete all data", DEMO_TEAL, function() { sentry_delete_data(); demo_say("Everything on this device was deleted"); }],
        [sentry_is_enabled() ? "Switch off" : "Switch on", DEMO_GREY, function() { sentry_set_enabled(!sentry_is_enabled()); demo_say(sentry_is_enabled() ? "On" : "Off: nothing is collected or sent"); }],
        ["Send now", DEMO_GREY, function() { sentry_flush(); demo_say(string(sentry_get_pending()) + " reports wait"); }],
        ["Crash: GML error", DEMO_RED, function() { sentry_add_breadcrumb("pressed the red button"); sentry_test_crash("gml"); }],
        [os_browser == browser_not_a_browser ? "Crash: bad pointer" : "JavaScript error", DEMO_RED, function() { sentry_add_breadcrumb("pressed the last button"); sentry_test_crash("null"); }]
    ];
}

function demo_step()
{
    if (!clicks || current_time < click_at) return;
    // the click test presses every button once by itself. The two crashes need two more starts
    click_at = current_time + 900;
    var _list = demo_actions(), _n = array_length(_list), _seen = "demo_clicks.txt", _round = file_exists(_seen) ? real(t_read(_seen)) : 0;
    if (_round > 0 && clicked == 0)
    {
        show_debug_message("CLICKS crash " + string(_round) + (sentry_crashed_last_run() || os_browser != browser_not_a_browser ? " ok" : " MISSED"));
        clicked = _n - 3 + _round;
        if (_round >= 2) { file_delete(_seen); show_debug_message("CLICKS=DONE"); clicks = false; sentry_flush(); alarm_end = current_time + 3000; return; }
    }
    if (clicked < _n - 2)
    {
        global.ui_press = _list[clicked][0];
        show_debug_message("CLICKS press " + global.ui_press);
        clicked++;
        if (_list[clicked - 1][0] == "Switch off") clicked--;   // it is called "Switch on" now: press it again
        return;
    }
    t_file(_seen, string(_round + 1));
    global.ui_press = _list[_round == 0 ? _n - 2 : _n - 1][0];
    show_debug_message("CLICKS press " + global.ui_press);
}

function demo_draw()
{
    var _ui = ui_begin(DEMO_BACK), _u = _ui.u, _w = _ui.w, _h = _ui.h, _pad = _u * 0.8, _wide = _w > _h * 1.1;
    var _side = _wide && (os_type == os_ios || os_type == os_android) ? _w * 0.06 : _pad;     // away from a phone's camera
    if (demo_switch_done()) return;
    ui_text(_side, _pad * 0.5, "GMSentry demo", _u * 1.5, DEMO_INK);
    var _where = sentry_is_ready() ? (sentry_catches_native_crashes() ? "Catches GML errors and crashes outside GML" : "Catches GML errors") : "Not started";
    ui_text(_side, _pad * 0.5 + _u * 2.1, _where + "   |   " + string(sentry_get_pending()) + " waiting", _u * 0.8, DEMO_SOFT, _w - _side * 2, fa_left, 1);
    var _list = demo_actions(), _cols = _wide ? 4 : 2, _gap = _u * 0.5, _y = _pad * 0.5 + _u * 4;
    var _rows = ceil(array_length(_list) / _cols), _bw = (_w - _side * 2 - _gap * (_cols - 1)) / _cols, _bh = clamp((_h * 0.58 - _y) / _rows - _gap, _u * 1.9, _u * 3.4);
    for (var _i = 0; _i < array_length(_list); _i++)
    {
        var _x = _side + (_i mod _cols) * (_bw + _gap), _by = _y + (_i div _cols) * (_bh + _gap);
        if (ui_button(_x, _by, _bw, _bh, _list[_i][0], _list[_i][1])) { var _f = method(self, _list[_i][2]); _f(); }
    }
    if (rects)
    {
        rects = false;
        for (var _i = 0; _i < array_length(_list); _i++) show_debug_message("BUTTON " + _list[_i][0] + "|" + string(floor(_side + (_i mod _cols) * (_bw + _gap) + _bw / 2)) + "|" + string(floor(_y + (_i div _cols) * (_bh + _gap) + _bh / 2)));
        show_debug_message("BUTTONS ready");
    }
    _y += _rows * (_bh + _gap) + _gap;
    draw_set_color(DEMO_CARD);
    draw_roundrect_ext(_side, _y, _w - _side, _h - _pad, 14, 14, false);
    _y += _u * 0.6;
    for (var _i = 0; _i < array_length(lines) && _y < _h - _pad - _u * 1.4; _i++) _y += ui_text(_side + _u * 0.7, _y, lines[_i], _u * 0.85, _i == 0 ? DEMO_INK : DEMO_SOFT, _w - _side * 2 - _u * 1.4, fa_left, 2);
    global.ui_press = "";
}

/// Ends the game after the click test
function demo_switch_done()
{
    if (variable_instance_exists(id, "alarm_end") && current_time > alarm_end) { alarm_end = infinity; if (os_browser == browser_not_a_browser) { game_end(); return true; } }
    return false;
}
