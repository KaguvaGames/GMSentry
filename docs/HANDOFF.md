# Hand-over notes

`E` is `source/GMSentry_gml/extensions/GMSentry`, `S` is `E/source`.

## Layout

- **GML does nearly everything** (`source/GMSentry_gml/scripts`): events, breadcrumbs, envelopes, the queue on disk, sending, limits, sessions, consent.
  - `GMSentry_functions`: the public functions. It can't be called `GMSentry`: the extension has that name, and GameMaker mixes them up.
  - `GMSentry_tools`: DSN, JSON writer, files, time, stack frames, paths, device.
  - `GMSentry_reports`: from an exception, a message or a file of the crash catcher to a finished event.
  - `GMSentry_queue`: envelopes, the queue, HTTP, rate limits, sessions, start and end.
  - `GMSentry_API`, `ExtensionCore_api`: made by extgen.
  - `obj_sentry` only passes on Async HTTP and Game End.
- **The native library** (`S/src/core/crash.cpp`, `apple.mm`) is sentry-native 0.17.8 with the `inproc` backend, linked statically, **without any network code**: its transport writes envelopes to `<save folder>/gmsentry/native/out`, with a made-up DSN. GML reads them at the next start, adds what is missing, and sends them. So there is one queue, one consent switch, one place that sends.
  - The scope (tags, user...) travels as one JSON text in `extra.gmsentry`, breadcrumbs as JSON in their message. The breadcrumb `clear` drops all before it.
  - `E/AndroidSource/Java/GMSentry.java`: Java exceptions nobody caught, and whether the app was in the background.
  - `E/GMSentry.js`: errors in browsers, `fetch`, the goodbye of a session when the page closes.
- The demo is `scr_demo` / `obj_demo` / `rm_start`, the self-test `scr_test` / `obj_test` / `rm_test`.
- Project files are written by `tools/gen_project.py`. Never use `gm-cli resourcetool`. After extgen, run `tools/sync_yy.py`.

## Build

| | |
|---|---|
| glue code, after a change of `S/spec.gmidl` | `tools/mac/sync_to_mac.sh`, `extgen.sh` on the Mac, `pull_generated.sh`, `tools/web/make_web.py` |
| Windows | `tools/windows/build_windows.ps1` |
| macOS | `cmake --preset macos-release && cmake --build --preset macos-release` in `S` |
| Linux | `tools/linux/build_linux.sh` (Ubuntu 22.04, for its older glibc) |
| Android | `tools/mac/build_android.sh` or `tools/windows/build_android.ps1` (NDK r27) |
| iOS | `tools/mac/build_ios.sh` |
| HTML5 | `tools/web/make_web.py` after a change of `GMSentry.js` or extgen |

Igor builds a copy, never this folder.

## Test

Start `python test_server/pretend_sentry.py`. It checks each envelope strictly: lengths, ids, times, levels, known fields, and that nothing personal is inside.

| | |
|---|---|
| Windows | `tools/windows/run_windows.ps1 -Work <folder>`; over SSH `run_task.ps1`, which starts it on the desktop |
| macOS, iOS simulator | `tools/mac/run_mac.sh`, `run_ios_sim.sh` |
| Android | `tools/windows/apk.ps1`, then `tools/mac/run_emulator.sh` |
| Linux | `tools/linux/run_linux.sh` |
| HTML5 | `tools/web/build_web.ps1`, `run_web.mjs <site> <out> autotest` or `mouse` |

The self-test really crashes the game, once for each kind, and is started again: the next run checks what arrived. `clicks` instead of `autotest` presses every button of the demo. **One test for one server:** two at the same time mix their reports. Give each its own `--port` and forward 18990 to it.

## Traps

- **Windows, full stack:** GameMaker's runner catches it itself and shows a message box, so sentry-native's last-chance handler never runs. `stack_is_full`, a vectored handler, comes first. The thread also needs room for it (`SetThreadStackGuarantee`).
- **macOS and iOS after a GML error:** the runner ends with a crash of its own. The crash catcher is stopped once the GML error is saved, or there would be two reports.
- **Browsers, GML errors:** the runner calls the GML handler with an empty text. The real one is in an object with shortened field names, which only a listener for `error` sees. The runner's listener comes first, so `GMSentry.js` looks at `window.event` when GML asks.
- **Browsers, files:** `buffer_load` of a short text file takes it for base64 and breaks it. Text is read and written with `file_text_*` there.
- **Browsers, pictures:** `buffer_copy` walks the whole source at each call: line by line, one picture stopped the game for 21 seconds. The self-test now has a time limit for it.
- **The sync scripts leave out compiled libraries.** On a fresh machine build or copy them first, or the game does not start.
- **HTML5 compiler:** `static a = 1, b = 2;` crashes it; `list[i++][k]`, `f()[$ "x"]` and `a[1][$ "x"]` give wrong code. Nested `?:` needs brackets.
- **HTML5 names:** a struct field named like a GameMaker function or variable is lost when read by name. Lists of pairs (`{ __pairs: [[name, value]] }`) go around it.
- **`json_stringify` writes `2.0`** for whole numbers. `__sentry_json` doesn't.
- `draw_clear_alpha` ignores the colour write mask: making a screenshot solid needs `draw_rectangle` with only alpha written.
- **YYC on Windows** needs GameMaker's Windows YYC module; it was missing on the test PC, so `run_windows.ps1 -Kind YYC` never ran to the end. `KIND=YYC` with `run_ios_sim.sh` works.
- GameMaker adds black bars when `application_surface` has another shape than the window (phones in a browser): the demo resizes it.
- Android's `http_request` answers 404 without text when there is no connection: this counts as "no internet".

## A newer sentry-native

Replace `S/third_party/sentry-native` with the new release's source zip without tests, examples and the other backends (crashpad, breakpad). Change the version in README, guide, `LICENSE-THIRD-PARTY.txt` and `CMakeLists.txt`, build all platforms, run all tests.
