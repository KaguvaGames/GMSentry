# GMSentry

Crash and error reports for GameMaker games, sent to [Sentry](https://sentry.io) or to a Sentry server of your own. Functions start with `sentry_`.

**Not made by Sentry and not connected with it.** "Sentry" is a trademark of Functional Software, Inc.

- **GML errors** nobody caught, with a stack that names your objects, events and scripts.
- **Crashes outside GML** on Windows, macOS, Linux, Android and iOS: bad pointers, C++ and Objective-C exceptions, Java exceptions, a full stack. Sent at the next start.
- **Your own reports:** caught errors, messages, what players write (User Feedback).
- **What led to it:** breadcrumbs, tags, contexts, release, environment. A log, files or a picture of the game, only when you ask.
- **Sessions:** how many games end without a crash, for each version.
- **Works offline:** reports wait on the device. Obeys Sentry's rate limits.
- **Privacy first:** nothing before `sentry_init`, no player by default, user names taken out of paths, an off switch, a consent switch that remembers the answer.

```gml
sentry_init("https://key@o1.ingest.sentry.io/123");   // your project's DSN

sentry_set_tag("level", "forest");
sentry_add_breadcrumb("opened the shop");
try { load_level(_file); } catch (_e) { sentry_capture_exception(_e); }
```

[Guide](docs/GUIDE.md) with every function. [Hand-over notes](docs/HANDOFF.md).

![The demo](docs/pictures/demo.png)

[On a phone](docs/pictures/demo_phone.png), [in the iOS simulator](docs/pictures/demo_ios.png)

## When to use it

**A good choice for:**

- Learning about errors and crashes your players meet, with what happened just before.
- Crashes outside GML too, sent the next time the game starts, and kept on the device while offline.
- Seeing how many games end without a crash in each version.

**Better with something else:**

- Bugs you can repeat on your own computer: GameMaker's Debugger shows them directly, with no account or server.
- Only writing errors to a file or showing a message: the built-in exception_unhandled_handler is enough.
- Counting levels, sales or how long people play: GMGameAnalytics is made for that.

## Try it

1. `python test_server/pretend_sentry.py` (Python 3.8 or newer, nothing to install): a small server on your computer that takes reports like Sentry does.
2. Run `source/GMSentry_gml/GMSentry.yyp` and press the buttons. The red ones crash the game.
3. See what came in at http://127.0.0.1:18990.

For your own Sentry project, put its DSN in `DEMO_DSN` (script `scr_demo`).

## Tests

The self-test (`-autotest`, `GMSENTRY_AUTOTEST=1`, `?autotest=1`) sends to the pretend server, which checks every envelope strictly. It tries limits, server trouble, no server, consent and deleting. Then it crashes the game for real, once for each kind, and the next start checks the report. The click test presses every button of the demo.

| Where (2026-12-21, runtime 2024.14.4.268, VM) | Self-test | Kinds of real crash reported | Click test |
|---|---|---|---|
| Windows 10 | 511 passed, 0 failed | 6 of 6 | all buttons |
| macOS (Apple silicon) | 531 passed, 0 failed | 7 of 7 | all buttons |
| Linux (Ubuntu 24.04) | 511 passed, 0 failed | 6 of 6 | all buttons |
| Android emulator (Android 15, arm64) | 522 passed, 0 failed | 7 of 7 | all buttons |
| iOS simulator | 522 passed, 0 failed | 7 of 7 | all buttons |
| iOS simulator, native code (YYC) | 522 passed, 0 failed (before the last change, to pictures) | 7 of 7 | |
| HTML5 (headless Edge) | 415 passed, 0 failed | 2 of 2 | all buttons, with a mouse and with touch |

The kinds: an error in GML, bad pointer, abort, illegal instruction, C++ exception, full stack; plus Objective-C exceptions (Apple) and Java exceptions (Android). In browsers: errors in GML and in JavaScript.

**Never tried:**

- **The real Sentry.** No account was made and nothing was sent to sentry.io. The format follows Sentry's documents and is checked by our own server, so send a test report from the demo before you rely on it.
- Real phones and tablets.
- Native code (YYC) anywhere but in the iOS simulator.
- A game signed for the App Store or the Mac App Store; Google Play.
- Firefox and Safari.
- Uploading debug files with `sentry-cli`.
- Long offline times, many thousands of players.

## Good to know

- **Line numbers:** games made as native code (YYC) have them in their GML stacks. Packaged games of the VM kind have none: GameMaker leaves them out.
- **Browsers:** GameMaker shortens names there, so web stacks don't name your scripts. Read the text and the breadcrumbs.
- **Size:** about 0.2 MB (Windows), 0.9 MB (macOS), 0.6 MB (Linux), 1 to 1.5 MB for each Android processor.
- Consoles and GX.games are not supported.
- An older extension is also called GMSentry, and Meseta's `gmlogging-suite` can talk to Sentry too. Both use some of the same function names (`sentry_init`...): don't put two of them in one game.

## Support

GMSentry is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva Games
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licence

[LICENSE](LICENSE): free, also in games you sell, with one line in the credits. The native library contains sentry-native (MIT) and small libraries: give [LICENSE-THIRD-PARTY.txt](LICENSE-THIRD-PARTY.txt) with your game.
