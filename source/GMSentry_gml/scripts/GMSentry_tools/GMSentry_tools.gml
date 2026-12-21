// GMSentry, internal: time, JSON, files, pictures, facts about the device. A game does not call anything in here.

function __sentry_fail(_error, _text)
{
    global.__sentry_error = _error;
    global.__sentry_problem = _text;
    __sentry_say(_text);
    return false;
}

function __sentry_say(_text)
{
    if (global.__sentry != undefined && global.__sentry.options.debug) show_debug_message("[GMSentry] " + _text);
}

function __sentry_real(_v, _else) { return is_numeric(_v) && !is_nan(_v) ? real(_v) : _else; }

/// Any value as text. A broken toString() of the game must not stop a report
function __sentry_text(_v)
{
    if (is_string(_v)) return _v;
    if (is_real(_v) && frac(_v) == 0 && abs(_v) < 1000000000000000) return string_format(_v, 0, 0);
    try { return string(_v); } catch (_e) { return "?"; }
}

function __sentry_level_ok(_l) { return is_string(_l) && (_l == "debug" || _l == "info" || _l == "warning" || _l == "error" || _l == "fatal"); }

/// Seconds since 1970, UTC
function __sentry_unix()
{
    var _tz = date_get_timezone();
    date_set_timezone(timezone_utc);
    var _t = (date_current_datetime() - 25569) * 86400;
    date_set_timezone(_tz);
    return _t;
}

/// 2026-12-21T09:05:07.250Z. Worked out here, because GameMaker's date functions depend on the time zone that is set
function __sentry_iso(_unix)
{
    var _ms = floor(_unix * 1000 + 0.5), _sec = floor(_ms / 1000), _rest = _ms - _sec * 1000;
    var _days = floor(_sec / 86400), _s = _sec - _days * 86400;
    // days to a date: the calendar repeats every 146097 days
    var _z = _days + 719468, _era = floor(_z / 146097), _doe = _z - _era * 146097;
    var _yoe = floor((_doe - floor(_doe / 1460) + floor(_doe / 36524) - floor(_doe / 146096)) / 365);
    var _doy = _doe - (365 * _yoe + floor(_yoe / 4) - floor(_yoe / 100)), _mp = floor((5 * _doy + 2) / 153);
    var _d = _doy - floor((153 * _mp + 2) / 5) + 1, _m = _mp < 10 ? _mp + 3 : _mp - 9, _y = _yoe + _era * 400 + (_m <= 2 ? 1 : 0);
    var _h = floor(_s / 3600), _min = floor((_s - _h * 3600) / 60);
    return __sentry_digits(_y, 4) + "-" + __sentry_digits(_m, 2) + "-" + __sentry_digits(_d, 2) + "T" + __sentry_digits(_h, 2) + ":" + __sentry_digits(_min, 2)
        + ":" + __sentry_digits(_s - _h * 3600 - _min * 60, 2) + "." + __sentry_digits(_rest, 3) + "Z";
}
function __sentry_digits(_v, _n) { return string_replace_all(string_format(_v, _n, 0), " ", "0"); }

/// 32 random hex digits. Never GameMaker's random(): that would change the game's own dice
function __sentry_uuid()
{
    static _count = 0;
    var _id = __sentry_native_uuid();
    if (is_string(_id) && string_length(_id) == 32) return _id;
    _count++;
    return md5_string_utf8(string(get_timer()) + "|" + string_format(date_current_datetime(), 0, 12) + "|" + string(_count) + "|" + game_save_id + "|" + string(current_time));
}

// ---------------------------------------------------------------------------------------------------------------------
// JSON. Not json_stringify: that writes 5 as 5.0, and in browsers it loses fields that are called like a variable of GameMaker (id, x,
// health...). So names that come from the game travel as pairs: { __pairs: [ [name, value], ... ] }
// ---------------------------------------------------------------------------------------------------------------------

function __sentry_json(_v, _depth = 0)
{
    if (_depth > 24) return "\"...\"";
    if (is_string(_v)) return json_stringify(__sentry_clean(_v));
    if (is_bool(_v)) return _v ? "true" : "false";
    if (is_undefined(_v)) return "null";
    if (is_array(_v))
    {
        var _out = "[", _n = min(array_length(_v), 1000);
        for (var _i = 0; _i < _n; _i++) _out += (_i > 0 ? "," : "") + __sentry_json(_v[_i], _depth + 1);
        return _out + "]";
    }
    if (is_method(_v)) return "\"function\"";
    if (is_struct(_v))
    {
        var _parts = "", _first = true;
        if (variable_struct_exists(_v, "__pairs"))
        {
            var _list = _v.__pairs;
            for (var _i = 0; _i < array_length(_list); _i++)
            {
                var _pair = _list[_i];
                if (is_undefined(_pair[1])) continue;
                _parts += (_first ? "" : ",") + json_stringify(_pair[0]) + ":" + __sentry_json(_pair[1], _depth + 1);
                _first = false;
            }
            return "{" + _parts + "}";
        }
        var _names = variable_struct_get_names(_v);
        for (var _i = 0; _i < array_length(_names); _i++)
        {
            var _x = _v[$ _names[_i]];
            if (is_method(_x) || is_undefined(_x)) continue;
            _parts += (_first ? "" : ",") + json_stringify(_names[_i]) + ":" + __sentry_json(_x, _depth + 1);
            _first = false;
        }
        return "{" + _parts + "}";
    }
    if (is_int64(_v) || is_int32(_v)) return string(_v);
    if (is_real(_v))
    {
        if (is_nan(_v) || is_infinity(_v)) return "null";
        if (frac(_v) == 0 && abs(_v) < 1000000000000000) return string_format(_v, 0, 0);
        var _t = string_format(_v, 0, 6);
        while (string_char_at(_t, string_length(_t)) == "0") _t = string_delete(_t, string_length(_t), 1);
        if (string_char_at(_t, string_length(_t)) == ".") _t = string_delete(_t, string_length(_t), 1);
        return _t == "" || _t == "-" || _t == "-0" ? "0" : _t;
    }
    return json_stringify(__sentry_clean(__sentry_text(_v)));   // an instance, a buffer, a sprite: "ref sprite spr_hero"
}

/// Hides the name of the computer's user: C:\Users\Ann\game -> C:\Users\~\game
function __sentry_clean(_t)
{
    if (string_length(_t) > 100000) _t = string_copy(_t, 1, 100000) + "...";
    if (global.__sentry != undefined && !global.__sentry.options.hide_paths) return _t;
    if (string_pos("sers", _t) == 0 && string_pos("SERS", _t) == 0 && string_pos("/home/", _t) == 0) return _t;
    static _marks = ["\\users\\", "/users/", "/home/"];
    for (var _m = 0; _m < 3; _m++)
    {
        var _from = 1;
        repeat (200)
        {
            var _low = string_lower(_t);
            if (string_length(_low) != string_length(_t)) _low = _t;    // a few letters get longer in lower case
            var _at = string_pos_ext(_marks[_m], _low, _from - 1);
            if (_at == 0) break;
            var _a = _at + string_length(_marks[_m]), _b = _a, _n = string_length(_t);
            while (_b <= _n && _b - _a < 80 && string_pos(string_char_at(_t, _b), "\\/\"'\n\r\t:*?<>|") == 0) _b++;
            _t = string_copy(_t, 1, _a - 1) + "~" + string_delete(_t, 1, _b - 1);
            _from = _a + 1;
        }
    }
    return _t;
}

/// Sets, changes or (undefined) removes a pair. True when something changed
function __sentry_pair_set(_list, _name, _value)
{
    for (var _i = 0; _i < array_length(_list); _i++) if (_list[_i][0] == _name)
    {
        if (is_undefined(_value)) { array_delete(_list, _i, 1); return true; }
        if (is_string(_value) && is_string(_list[_i][1]) && _value == _list[_i][1]) return false;
        _list[_i][1] = _value;
        return true;
    }
    if (is_undefined(_value)) return false;
    array_push(_list, [_name, _value]);
    return true;
}

/// A struct (or pairs) as pairs, one level deep
function __sentry_pairs(_v)
{
    if (!is_struct(_v)) return [];
    if (variable_struct_exists(_v, "__pairs")) return variable_clone(_v.__pairs);
    var _names = variable_struct_get_names(_v), _out = [];
    for (var _i = 0; _i < array_length(_names); _i++) array_push(_out, [_names[_i], _v[$ _names[_i]]]);
    return _out;
}

/// Adds what is in _more and not in _list yet
function __sentry_pairs_add(_list, _more)
{
    for (var _i = 0; _i < array_length(_more); _i++)
    {
        var _is = false;
        for (var _k = 0; _k < array_length(_list); _k++) if (_list[_k][0] == _more[_i][0]) { _is = true; break; }
        if (!_is) array_push(_list, _more[_i]);
    }
    return _list;
}

// ---------------------------------------------------------------------------------------------------------------------
// Files
// ---------------------------------------------------------------------------------------------------------------------

function __sentry_file_write(_name, _text)
{
    if (os_browser != browser_not_a_browser)    // there buffer_load breaks short files. Ours have one line
    {
        var _f = file_text_open_write(_name);
        if (_f == -1) return false;
        file_text_write_string(_f, _text);
        file_text_close(_f);
        return true;
    }
    var _b = buffer_create(string_byte_length(_text) + 1, buffer_grow, 1), _ok = true;
    buffer_write(_b, buffer_text, _text);
    try { buffer_save_ext(_b, _name, 0, buffer_tell(_b)); } catch (_e) { _ok = false; }
    buffer_delete(_b);
    return _ok;
}

function __sentry_file_read(_name)
{
    if (!file_exists(_name)) return "";
    if (os_browser != browser_not_a_browser)
    {
        var _f = file_text_open_read(_name), _line = _f == -1 ? "" : file_text_read_string(_f);
        if (_f != -1) file_text_close(_f);
        return _line;
    }
    var _b = -1, _t = "";
    try
    {
        _b = buffer_load(_name);
        if (_b < 0) return "";
        _t = __sentry_buffer_text(_b, 0, buffer_get_size(_b));
    }
    catch (_e) { _t = ""; }
    if (_b >= 0) buffer_delete(_b);
    return _t;
}

function __sentry_buffer_text(_b, _from, _n)
{
    if (_n <= 0) return "";
    var _t = buffer_create(_n + 1, buffer_fixed, 1);
    buffer_copy(_b, _from, _n, _t, 0);
    buffer_poke(_t, _n, buffer_u8, 0);
    buffer_seek(_t, buffer_seek_start, 0);
    var _out = buffer_read(_t, buffer_string);
    buffer_delete(_t);
    return _out;
}

function __sentry_delete(_name) { if (_name != "" && file_exists(_name)) file_delete(_name); }

function __sentry_json_read(_text)
{
    if (!is_string(_text) || _text == "") return undefined;
    try { return json_parse(_text); } catch (_e) { return undefined; }
}

function __sentry_attachment(_name, _source, _type)
{
    _name = string(_name);
    if (_name == "") return undefined;
    if (is_string(_source)) return _source == "" ? undefined : { name: _name, type: string(_type), path: _source, data: -1 };
    try { if (!buffer_exists(_source)) return undefined; } catch (_e) { return undefined; }
    var _size = max(1, buffer_get_used_size(_source)), _copy = buffer_create(_size, buffer_fixed, 1);
    buffer_copy(_source, 0, _size, _copy, 0);
    return { name: _name, type: string(_type), path: "", data: _copy };
}
function __sentry_attachment_free(_a) { if (_a.data != -1) buffer_delete(_a.data); _a.data = -1; }

// ---------------------------------------------------------------------------------------------------------------------
// A picture of the game as PNG, made here: surface_save can't write to memory, and in browsers it starts a download
// ---------------------------------------------------------------------------------------------------------------------

/// A buffer with the PNG of the application surface (at most 1280 on its longer side, 640 in browsers), or -1
function __sentry_screenshot()
{
    if (!surface_exists(application_surface)) return -1;
    var _sw = surface_get_width(application_surface), _sh = surface_get_height(application_surface);
    if (_sw < 1 || _sh < 1) return -1;
    var _most = os_browser == browser_not_a_browser ? 1280 : 640;   // browsers read the picture back byte by byte
    var _f = min(1, _most / _sw, _most / _sh), _w = max(1, floor(_sw * _f)), _h = max(1, floor(_sh * _f));
    var _small = surface_create(_w, _h);
    if (!surface_exists(_small)) return -1;
    surface_set_target(_small);
    draw_clear_alpha(c_black, 1);
    var _blend = gpu_get_blendenable(), _alpha = draw_get_alpha(), _shader = shader_current();
    if (_shader != -1) shader_reset();
    gpu_set_blendenable(false);
    draw_surface_stretched_ext(application_surface, 0, 0, _w, _h, c_white, 1);
    gpu_set_colorwriteenable(false, false, false, true);    // see-through places would look empty in Sentry
    draw_set_alpha(1);
    draw_rectangle(-1, -1, _w + 1, _h + 1, false);
    draw_set_alpha(_alpha);
    gpu_set_colorwriteenable(true, true, true, true);
    gpu_set_blendenable(_blend);
    if (_shader != -1) shader_set(_shader);
    surface_reset_target();
    var _pixels = buffer_create(_w * _h * 4, buffer_fixed, 1);
    buffer_get_surface(_pixels, _small, 0);
    surface_free(_small);
    // every line of a PNG starts with a byte that says how it is written: 0 = as it is
    var _line = _w * 4, _raw = buffer_create((_line + 1) * _h, buffer_fixed, 1);
    buffer_fill(_raw, 0, buffer_u8, 0, (_line + 1) * _h);
    if (os_browser == browser_not_a_browser) for (var _y = 0; _y < _h; _y++) buffer_copy(_pixels, _y * _line, _line, _raw, _y * (_line + 1) + 1);
    else
    {
        // in browsers buffer_copy walks the whole source each time: 21 seconds for one picture
        buffer_seek(_pixels, buffer_seek_start, 0);
        buffer_seek(_raw, buffer_seek_start, 0);
        repeat (_h)
        {
            buffer_write(_raw, buffer_u8, 0);
            repeat (_w) buffer_write(_raw, buffer_u32, buffer_read(_pixels, buffer_u32));
        }
    }
    buffer_delete(_pixels);
    var _packed = buffer_compress(_raw, 0, (_line + 1) * _h);
    buffer_delete(_raw);
    if (_packed < 0) return -1;
    var _size = buffer_get_size(_packed), _png = buffer_create(_size + 57, buffer_fixed, 1);
    static _sign = [137, 80, 78, 71, 13, 10, 26, 10];
    for (var _i = 0; _i < 8; _i++) buffer_write(_png, buffer_u8, _sign[_i]);
    __sentry_png_u32(_png, 13);
    var _from = buffer_tell(_png);
    __sentry_png_name(_png, "IHDR");
    __sentry_png_u32(_png, _w);
    __sentry_png_u32(_png, _h);
    buffer_write(_png, buffer_u8, 8);   // bits
    buffer_write(_png, buffer_u8, 6);   // red, green, blue, alpha
    repeat (3) buffer_write(_png, buffer_u8, 0);
    __sentry_png_u32(_png, __sentry_crc(_png, _from, 17));
    __sentry_png_u32(_png, _size);
    _from = buffer_tell(_png);
    __sentry_png_name(_png, "IDAT");
    buffer_copy(_packed, 0, _size, _png, _from + 4);
    buffer_delete(_packed);
    buffer_seek(_png, buffer_seek_start, _from + 4 + _size);
    __sentry_png_u32(_png, __sentry_crc(_png, _from, _size + 4));
    __sentry_png_u32(_png, 0);
    _from = buffer_tell(_png);
    __sentry_png_name(_png, "IEND");
    __sentry_png_u32(_png, __sentry_crc(_png, _from, 4));
    return _png;
}
function __sentry_png_u32(_b, _v)
{
    buffer_write(_b, buffer_u8, floor(_v / 16777216) mod 256);
    buffer_write(_b, buffer_u8, floor(_v / 65536) mod 256);
    buffer_write(_b, buffer_u8, floor(_v / 256) mod 256);
    buffer_write(_b, buffer_u8, _v mod 256);
}
function __sentry_png_name(_b, _t) { for (var _i = 1; _i <= 4; _i++) buffer_write(_b, buffer_u8, ord(string_char_at(_t, _i))); }

/// The checksum PNG wants. GameMaker's buffer_crc32 leaves out the last step on some platforms, so it is tried out first
function __sentry_crc(_b, _from, _size)
{
    static _kind = -1;
    static _table = undefined;
    if (_kind == -1)
    {
        var _t = buffer_create(9, buffer_fixed, 1);
        for (var _i = 0; _i < 9; _i++) buffer_write(_t, buffer_u8, 49 + _i);
        var _c = __sentry_u32(buffer_crc32(_t, 0, 9));
        buffer_delete(_t);
        _kind = _c == 3421780262 ? 0 : (4294967295 - _c == 3421780262 ? 1 : 2);
    }
    if (_kind == 0) return __sentry_u32(buffer_crc32(_b, _from, _size));
    if (_kind == 1) return 4294967295 - __sentry_u32(buffer_crc32(_b, _from, _size));
    if (_table == undefined)
    {
        _table = array_create(256, 0);
        for (var _n = 0; _n < 256; _n++)
        {
            var _x = _n;
            repeat (8) _x = (_x & 1) ? (0xEDB88320 ^ (_x >> 1)) : (_x >> 1);
            _table[_n] = _x;
        }
    }
    var _r = 0xFFFFFFFF;
    for (var _i = 0; _i < _size; _i++) _r = _table[(_r ^ buffer_peek(_b, _from + _i, buffer_u8)) & 0xFF] ^ (_r >> 8);
    return __sentry_u32(_r ^ 0xFFFFFFFF);
}
function __sentry_u32(_v) { _v = real(_v); return _v < 0 ? _v + 4294967296 : _v; }

// ---------------------------------------------------------------------------------------------------------------------
// Facts about the device: only what helps to find an error
// ---------------------------------------------------------------------------------------------------------------------

function __sentry_device()
{
    var _os = "", _version = "", _model = "", _maker = "", _gpu = "";
    if (os_browser == browser_not_a_browser)    // in browsers Sentry reads the browser from the request itself
    {
        switch (os_type)
        {
            case os_windows: _os = "Windows"; _version = string(os_version >> 16) + "." + string(os_version & 0xffff); break;
            case os_macosx: _os = "macOS"; break;
            case os_linux: _os = "Linux"; break;
            case os_android: _os = "Android"; break;
            case os_ios: _os = "iOS"; break;
            default: _os = "other";
        }
        try
        {
            var _info = os_get_info();
            if (ds_exists(_info, ds_type_map))
            {
                _model = __sentry_info(_info, "MODEL");
                _maker = __sentry_info(_info, "MANUFACTURER");
                if (os_type == os_android) _version = __sentry_info(_info, "RELEASE");
                _gpu = __sentry_info(_info, "video_adapter_description");
                if (_gpu == "") _gpu = __sentry_info(_info, "gl_renderer_string");
                if (_gpu == "") _gpu = __sentry_info(_info, "GL_RENDERER");
                ds_map_destroy(_info);
            }
        }
        catch (_e) { }
    }
    var _pairs = [];
    if (_os != "") array_push(_pairs, ["os", { type: "os", name: _os, version: _version == "" ? undefined : _version }]);
    var _d = { type: "device", screen_resolution: string(display_get_width()) + "x" + string(display_get_height()) };
    if (_model != "") _d.model = _model;
    if (_maker != "") _d.manufacturer = _maker;
    array_push(_pairs, ["device", _d]);
    if (_gpu != "") array_push(_pairs, ["gpu", { type: "gpu", name: _gpu }]);
    return _pairs;
}
function __sentry_info(_map, _key) { var _v = _map[? _key]; return is_string(_v) ? _v : ""; }
