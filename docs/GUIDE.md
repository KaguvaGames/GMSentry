# GMSentry guide

Every function, with what it does. Import the local package, or copy the extension `GMSentry`, the scripts `GMSentry_functions`, `GMSentry_tools`, `GMSentry_reports`, `GMSentry_queue`, `GMSentry_API`, `ExtensionCore_api` and the object `obj_sentry` into your game.

- [Start](#start)
- [Options](#options)
- [What a report holds](#what-a-report-holds)
- [Reports](#reports)
- [What every later report knows](#what-every-later-report-knows)
- [Crashes](#crashes)
- [Sessions: how many games end without a crash](#sessions-how-many-games-end-without-a-crash)
- [Sending, and playing without internet](#sending-and-playing-without-internet)
- [Privacy](#privacy)
- [Errors of GMSentry itself](#errors-of-gmsentry-itself)
- [Platform notes](#platform-notes)
- [Testing without a Sentry account](#testing-without-a-sentry-account)

## Start

Make a project in Sentry (sentry.io, or a Sentry server of your own). Its settings show a **DSN** under *Client Keys*: a web address that says where reports go. It may be in a public game: it only allows sending. Then, in the first object of your game:

```gml
var _o = new SentryOptions();
_o.environment = "beta";
sentry_init("https://key@o1.ingest.sentry.io/123", _o);
```

`sentry_init("...")` without options is enough. From then on, GML errors nobody caught, crashes outside GML and game sessions are reported by themselves. **Before this line nothing is sent, written or collected.**

| Function | |
|---|---|
| `sentry_init(dsn, [options])` | Starts. True when it works; false for a wrong DSN. |
| `sentry_close()` | Stops, and ends the session. What was not sent stays on the device for the next start. |
| `sentry_is_ready()` | True between the two. |
| `sentry_get_version()` | "1.0.0". |

GMSentry works by itself: it needs no calls in Step events. `obj_sentry` is made by `sentry_init` and is persistent.

## Options

Fields of `new SentryOptions()`:

| Field | Default | |
|---|---|---|
| `release` | "" | Which version of the game this is. "" makes `<project>@<version>` from the game's options. |
| `environment` | "" | "" makes "development" when the game was started from GameMaker, "production" otherwise. |
| `dist` | "" | Tells builds of one release apart. |
| `sample_rate` | 1 | 0.25 sends one report of four, picked by chance. Counts for crashes too. |
| `require_consent` | false | True: nothing is sent, and reports stay in memory, until `sentry_set_consent(true)`. |
| `catch_errors` | true | Reports GML errors nobody caught. Uses `exception_unhandled_handler`. |
| `crash_message` | "The game has to close..." | Shown to the player after such an error. "" shows nothing. |
| `exit_code` | 1 | The game's exit code after such an error. |
| `on_crash` | none | `function(exception, event_id)`, called after such an error was saved. A good place to save the player's game. |
| `native_crashes` | true | Reports crashes outside GML ([where](#crashes)). |
| `hang_seconds` | 0 | Reports a game that stood still this long: 5 is a good value. 0 is off. Windows, macOS, Linux. |
| `sessions` | true | Counts game sessions with and without a crash. |
| `auto_breadcrumbs` | true | A breadcrumb for each new room. |
| `max_breadcrumbs` | 100 | 0 to 100. |
| `attach_screenshot` | false | A picture of the game with each GML error nobody caught. |
| `attach_log` | false | The last 300 lines of `sentry_log` with each report. |
| `send_device_info` | true | System and version, device model, graphics card, screen size. |
| `hide_paths` | true | `C:\Users\Ann\...` becomes `C:\Users\~\...`, everywhere in a report. |
| `before_send` | none | `function(event)`, called for each report. Return the event, changed or not, or `undefined` to drop it. |
| `on_sent` | none | `function(event_id, ok, http_status)`, called when a report was taken or refused. |
| `max_queue` | 30 | How many reports may wait on the device. The oldest go first. |
| `max_per_minute` | 20 | An error in every step must not flood your project. |
| `debug` | false | Tells in the output window what happens. |

## What a report holds

The error's type and text, its stack, breadcrumbs, release, environment, GameMaker's version, room, frame rate, your tags and contexts, and (with `send_device_info`) the device. `hide_paths` cleans user names out of paths.

**The stack** names scripts and events the way you know them: `obj_hero Step_0` in `objects/obj_hero/Step_0.gml`, `buy_sword` for a script function. Games made as native code (YYC) also have line numbers. Packaged games of the VM kind have none: GameMaker leaves them out. In browsers, GameMaker shortens all names (`_IW3`), so web stacks help little; the text of the error and the breadcrumbs do.

Sentry puts equal errors together by their stack. Where that is not what you want, give a `fingerprint` in the hint.

## Reports

All of them return the report's id (32 letters and digits), or "" when nothing was made: then see `sentry_get_last_error()`.

| Function | |
|---|---|
| `sentry_capture_exception(exception, [hint])` | An error you caught. Also takes text or a struct you threw yourself. |
| `sentry_capture_message(text, [level], [hint])` | A sentence of your own. Level: "debug", "info" (the default), "warning", "error", "fatal". |
| `sentry_capture_event(event, [hint])` | A struct in [Sentry's own format](https://develop.sentry.dev/sdk/data-model/event-payloads/). What is missing is added. |
| `sentry_capture_feedback(text, [name], [email], [event_id])` | What a player wrote. It appears under *User Feedback*. Give a name or e-mail only if the player typed them for this. |
| `sentry_get_last_event_id()` | The last report's id, for example to show it to a player who asks for help. |

```gml
try { load_level(_file); }
catch (_e) { sentry_capture_exception(_e, { tags: { file: _file }, screenshot: true }); }
```

**The hint**, for one report only. All fields are optional:

| Field | |
|---|---|
| `level` | Another level. |
| `tags` | A struct of texts, to search by. |
| `extra` | A struct of anything, to read. |
| `fingerprint` | An array of texts: reports with the same one are one issue. |
| `screenshot` | True: a picture of the game as it was last drawn. |
| `log` | True: the last lines of `sentry_log`. |
| `attachments` | An array of `{ name, source, type }`. Source: a path or a buffer. |
| `stack` | True, only for `sentry_capture_message`: where in the game it was called. |

The same GML error from the same place is reported once a minute, not in every step.

## What every later report knows

| Function | |
|---|---|
| `sentry_add_breadcrumb(message, [category], [level], [data], [type])` | Something that happened: "opened the shop". Reports show the last ones before the error. |
| `sentry_clear_breadcrumbs()` | |
| `sentry_set_tag(name, value)` | To search and filter by: `sentry_set_tag("level", "forest")`. At most 32 letters for the name, 200 for the value. |
| `sentry_remove_tag(name)` | |
| `sentry_set_context(name, struct)` | A block of details: `sentry_set_context("hero", { health: 3, weapon: "bow" })`. |
| `sentry_remove_context(name)` | |
| `sentry_set_user(id, [username], [email], [data])` | Who plays. **Nobody by default**, see [Privacy](#privacy). |
| `sentry_clear_user()` | |
| `sentry_add_attachment(name, source, [type])` | Goes with every later report. Source: the path of a file, read when a report is made, or a buffer, copied now. |
| `sentry_remove_attachment(name)` | |
| `sentry_log(text)` | Writes to the output window like `show_debug_message`, and keeps the line for `attach_log`. |

A crash outside GML knows them too: tags, contexts, the user and breadcrumbs are kept up to date on the native side. Attachments and pictures go only with reports GML makes; the log goes with both.

## Crashes

| | GML errors | Crashes outside GML | Other |
|---|---|---|---|
| Windows | yes | bad pointers, abort, illegal instructions, C++ errors, full stack | game stands still |
| macOS | yes | the same, and Objective-C exceptions | game stands still |
| Linux | yes | the same as Windows | game stands still |
| Android | yes | the same as Windows | Java exceptions |
| iOS | yes | the same as macOS | |
| HTML5 | yes | (JavaScript errors) | |

**A GML error nobody caught:** the report is saved and sent at once if there is time, `on_crash` runs, the player sees `crash_message`, the game ends. If it could not be sent, it is sent at the next start.

**A crash outside GML** (in another extension, a driver, GameMaker's runner): the game is gone, so the report is written to a file and sent at the next start. `sentry_crashed_last_run()` tells you then. It comes from [sentry-native](https://github.com/getsentry/sentry-native). Names of functions are there when the system knows them. For the rest, upload your debug files (`.pdb`, the unstripped `.so`, `.dSYM`) with Sentry's own `sentry-cli`.

| Function | |
|---|---|
| `sentry_crashed_last_run()` | True when the run before this one ended in a crash. |
| `sentry_catches_native_crashes()` | True where crashes outside GML are caught right now. |
| `sentry_test_crash([kind])` | **Crashes the game**, to try it out. "null", "abort", "illegal", "stack", "throw", "objc" (Apple), "java" (Android), "gml". |

What nobody can catch: the system or the player killing the game (Task Manager, low memory on a phone), and a power cut.

If your game or another extension also calls `exception_unhandled_handler`, the last call wins. Either set `catch_errors = false` and call `sentry_capture_exception(_e, { level: "fatal" })` in your handler, or do your work in `on_crash`.

## Sessions: how many games end without a crash

With `sessions` on, Sentry's *Releases* page shows the share of sessions without a crash for each version. A session begins at `sentry_init` and ends with the game. A phone app that the player swipes away, or that the system closes in the background, counts as ended well. A game that disappears without a word (killed, power cut) counts as "abnormal". A session has a number made by chance for that session alone, and no player: Sentry can count sessions, not people, unless you call `sentry_set_user`.

## Sending, and playing without internet

Reports are written to the game's save folder first (`gmsentry/`), then sent one by one. Without internet they wait there and go at the next start or when the connection is back. After a failure GMSentry waits 5 seconds, then longer each time, at most 5 minutes. When Sentry says "not now" (limits of your plan), GMSentry obeys for as long as Sentry asks, for that kind of report only.

| Function | |
|---|---|
| `sentry_get_pending()` | How many reports wait or are on their way. |
| `sentry_flush()` | Tries again now. |

## Privacy

- **Nothing before `sentry_init`,** and only to the address in your DSN.
- **No player by default.** No name, no account, no number that stays the same between runs. `sentry_set_user` changes that: it is personal data, so tell your players.
- Sentry's server sees the IP address of whoever sends, like every web server. GMSentry never puts one in a report. Turn off storing them in your Sentry project: *Security & Privacy > Prevent Storing of IP Addresses*.
- Pictures, the log and attachments go only when you ask for them. A picture can show a player's name or a chat.
- User names in paths are hidden (`hide_paths`). Use `before_send` to take out more:

```gml
_o.before_send = function(_event) {
    variable_struct_remove(_event, "breadcrumbs");
    return _event;          // or undefined: this report is dropped
};
```

| Function | |
|---|---|
| `sentry_set_enabled(on)` | The off switch. False: nothing is collected or sent until true. Not remembered: call it at each start, after `sentry_init`. |
| `sentry_is_enabled()` | |
| `sentry_set_consent(yes)` | The player's answer, with `require_consent`. It is remembered. No also deletes what waits on the device. |
| `sentry_get_consent()` | 1 yes (or not asked for), 0 no, -1 not decided yet. |
| `sentry_delete_data()` | Deletes everything GMSentry has on this device, also the answer. Works before `sentry_init` too. What Sentry's server has, you delete there. |

With `require_consent`, errors before the player's answer are kept in memory only, and are lost if the game ends first. Crashes outside GML are caught only after a yes.

App stores ask what your game collects: with GMSentry it is crash data and diagnostics, not linked to the player (linked if you call `sentry_set_user`). This is no legal advice.

## Errors of GMSentry itself

GMSentry never throws. A function that did nothing returns false or "", and these tell why:

`sentry_get_last_error()` gives a `SentryError`; `sentry_get_last_error_text()` gives a sentence for you.

| `SentryError` | |
|---|---|
| `None` | |
| `NotReady` | `sentry_init` was not called. |
| `BadDsn` | This is not a DSN. |
| `BadArgument` | |
| `Off` | Switched off. |
| `NoConsent` | The player said no. |
| `Sampled` | `sample_rate` left this one out. |
| `Repeated` | The same error less than a minute ago. |
| `TooMany` | More than `max_per_minute`. |
| `Dropped` | `before_send` dropped it. |
| `Failed` | The report could not be made. |

## Platform notes

- **Android:** needs the *Internet* permission (*Game Options > Android > Permissions*). Android 6 or newer.
- **iOS:** 15.0 or newer. In Xcode's debugger, the debugger gets the crash first: start the game from the home screen to try it.
- **macOS:** with the App Sandbox, *Outgoing connections* must be on.
- **Windows:** when the stack is full, GameMaker shows its own message box after the report was saved.
- **HTML5:** all errors are GML or JavaScript errors. The report goes out at once, with the page still open; what does not fit in the browser's storage (400 KB, often because of a picture) lives only as long as the page. A page served with https can't send to an http server.
- **Pictures** are at most 1280 pixels on the longer side, 640 in browsers. Making one holds the game up for a moment, longest in browsers (about a second on a laptop). Use it for rare reports.
- **Names on HTML5:** GameMaker shortens the names of struct fields on the web. Tags and contexts keep theirs, except a name that is also a GameMaker function or variable (`score`, `health`, `random`): pick another.
- **Linux:** made on Ubuntu 22.04, needs glibc 2.34 or newer.
- **Consoles and GX.games:** not supported.

## Testing without a Sentry account

`python test_server/pretend_sentry.py` is a small server that takes reports like Sentry does, checks them strictly, and shows them at http://127.0.0.1:18990. The demo's DSN points to it. Phones and other computers can't reach that address: use `adb reverse tcp:18990 tcp:18990` for Android.
