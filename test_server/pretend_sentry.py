"""A pretend Sentry server for tests, on this computer only. It takes envelopes like Sentry does, checks them strictly, and tells
what it got. Nothing goes to sentry.io. Python 3.8 or newer, nothing to install.

    python test_server/pretend_sentry.py [--port 18990] [--save folder]

DSN for a game on the same computer:  http://testkey@127.0.0.1:18990/42

What the self-test uses:
    GET /test/reset                      forgets everything
    GET /test/list                       {"envelopes": [...], "refused": n, "problems": [...]}
    GET /test/mode?status=429&count=2&limits=60:error&retry=5&delay=0
                                         the next <count> envelopes get this answer
    GET /                                a page for people with what came in
"""
import argparse, html, json, os, re, struct, sys, threading, time, zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit, parse_qs

KEY, PROJECT = "testkey", "42"
LOCK = threading.Lock()
STATE = {"envelopes": [], "problems": [], "refused": 0, "mode": None}
SAVE = None
SAVED = [0]

HEX32 = re.compile(r"^[0-9a-f]{32}$")
TIME = re.compile(r"^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(\.\d+)?Z$")
LEVELS = {"fatal", "error", "warning", "info", "debug"}
KNOWN = {"event_id", "timestamp", "platform", "level", "logger", "transaction", "server_name", "release", "dist", "tags", "environment", "modules",
         "extra", "fingerprint", "errors", "exception", "message", "threads", "template", "breadcrumbs", "user", "request", "contexts", "sdk",
         "debug_meta", "type", "stacktrace"}
# these would say who the player is or which device it is, and nobody asked for them
PERSONAL = ("ip_address", "server_name", "device_id", "device_unique_identifier", "hostname", "mac_address", "udid")


def no_constants(x):
    raise ValueError("JSON may not hold " + x)


def load(raw, what, out):
    try:
        return json.loads(raw.decode("utf-8"), parse_constant=no_constants)
    except Exception as e:
        out.append("%s is not JSON: %s" % (what, e))
        return None


def is_time(v):
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        return abs(v - time.time()) < 40 * 86400
    m = TIME.match(v) if isinstance(v, str) else None
    if not m:
        return False
    y, mo, d, h, mi, s = [int(x) for x in m.groups()[:6]]
    try:
        import calendar
        return 1 <= mo <= 12 and h < 24 and mi < 60 and s < 60 and abs(calendar.timegm((y, mo, d, h, mi, s)) - time.time()) < 40 * 86400
    except Exception:
        return False


def walk(v, path, out):
    if isinstance(v, dict):
        for k, x in v.items():
            if k in PERSONAL:
                out.append("personal data: %s.%s" % (path, k))
            if k.startswith("__"):
                out.append("an inner name got out: %s.%s" % (path, k))
            walk(x, path + "." + k, out)
    elif isinstance(v, list):
        for i, x in enumerate(v):
            walk(x, "%s[%d]" % (path, i), out)


def check_stack(st, where, out):
    if not isinstance(st, dict) or not isinstance(st.get("frames"), list) or not st["frames"]:
        out.append(where + ": a stacktrace without frames")
        return
    for f in st["frames"]:
        if not any(k in f for k in ("function", "filename", "instruction_addr", "module")):
            out.append(where + ": a frame that says nothing")
        for k in ("lineno", "colno"):
            if k in f and (not isinstance(f[k], int) or f[k] < 0):
                out.append(where + ": %s is %r" % (k, f[k]))


def check_event(e, header_id, feedback, out):
    if not isinstance(e, dict):
        out.append("the event is no object")
        return
    if not HEX32.match(str(e.get("event_id"))):
        out.append("bad event_id %r" % e.get("event_id"))
    if e.get("event_id") != header_id:
        out.append("event_id of the envelope and of the event differ")
    if not is_time(e.get("timestamp")):
        out.append("bad timestamp %r" % e.get("timestamp"))
    if e.get("level") not in LEVELS:
        out.append("bad level %r" % e.get("level"))
    if not isinstance(e.get("platform"), str):
        out.append("no platform")
    for k in e:
        if k not in KNOWN:
            out.append("unknown field %s" % k)
    for k in ("release", "environment"):
        v = e.get(k)
        if not isinstance(v, str) or not v or len(v) > 200 or re.search(r"[\n\t/\\]", v):
            out.append("bad %s %r" % (k, v))
    if len(e.get("environment", "")) > 64:
        out.append("environment is too long")
    tags = e.get("tags", {})
    if not isinstance(tags, dict):
        out.append("tags is no object")
    else:
        for k, v in tags.items():
            if not isinstance(v, str) or len(v) > 200 or "\n" in v or not (0 < len(k) <= 32):
                out.append("bad tag %r=%r" % (k, v))
    sdk = e.get("sdk", {})
    if sdk.get("name") != "kaguva.gamemaker" or not sdk.get("version") or sdk.get("settings", {}).get("infer_ip") != "never":
        out.append("bad sdk %r" % sdk)
    c = e.get("contexts", {})
    if not isinstance(c, dict) or any(not isinstance(x, dict) for x in c.values()):
        out.append("contexts must hold objects")
    for b in (e.get("breadcrumbs") or {}).get("values", []) if isinstance(e.get("breadcrumbs"), dict) else (e.get("breadcrumbs") or []):
        if not is_time(b.get("timestamp")) or b.get("level", "info") not in LEVELS:
            out.append("bad breadcrumb %r" % b)
    if feedback:
        f = c.get("feedback") if isinstance(c, dict) else None
        if not isinstance(f, dict) or not isinstance(f.get("message"), str) or not f["message"]:
            out.append("feedback without a message")
    else:
        x = e.get("exception")
        if x is None and "message" not in e:
            out.append("an event without exception and message")
        if x is not None:
            values = x.get("values") if isinstance(x, dict) else x
            if not isinstance(values, list) or not values:
                out.append("exception without values")
            else:
                for v in values:
                    if not v.get("type") and not v.get("value"):
                        out.append("an exception without type and value")
                    if "stacktrace" in v:
                        check_stack(v["stacktrace"], "exception", out)
                    m = v.get("mechanism")
                    if m is not None and not m.get("type"):
                        out.append("a mechanism without a type")
        if "message" in e and not (isinstance(e["message"], str) or isinstance(e["message"].get("formatted"), str)):
            out.append("bad message")
    walk(e, "event", out)


def check_session(s, out):
    if not isinstance(s, dict):
        out.append("the session is no object")
        return
    if not HEX32.match(str(s.get("sid"))):
        out.append("session: bad sid")
    for k in ("started", "timestamp"):
        if not isinstance(s.get(k), str) or not is_time(s.get(k)):
            out.append("session: bad %s %r" % (k, s.get(k)))
    if s.get("status") not in ("ok", "exited", "crashed", "abnormal"):
        out.append("session: bad status %r" % s.get("status"))
    if not isinstance(s.get("errors"), int) or s["errors"] < 0:
        out.append("session: bad errors %r" % s.get("errors"))
    if "init" in s and not isinstance(s["init"], bool):
        out.append("session: init must be true or false")
    if "duration" in s and not isinstance(s["duration"], (int, float)):
        out.append("session: bad duration")
    if not isinstance(s.get("attrs"), dict) or not s["attrs"].get("release") or not s["attrs"].get("environment"):
        out.append("session: attrs need release and environment")
    if "did" in s:
        out.append("session: did would tell one player from another, and nobody asked for it")
    for k in s:
        if k not in ("sid", "init", "started", "timestamp", "status", "errors", "seq", "duration", "attrs"):
            out.append("session: unknown field " + k)


def check_png(data, out):
    """Every chunk's checksum and length, and that the picture unpacks to exactly its size. Returns (width, height, colours)"""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        out.append("no PNG")
        return None
    at, w, h, packed, last = 8, 0, 0, b"", b""
    while at + 12 <= len(data):
        n = struct.unpack(">I", data[at:at + 4])[0]
        name, body = data[at + 4:at + 8], data[at + 8:at + 8 + n]
        if zlib.crc32(name + body) & 0xffffffff != struct.unpack(">I", data[at + 8 + n:at + 12 + n])[0]:
            out.append("PNG: wrong checksum in %s" % name)
        if name == b"IHDR":
            w, h = struct.unpack(">II", body[:8])
        elif name == b"IDAT":
            packed += body
        last = name
        at += 12 + n
    if at != len(data) or last != b"IEND":
        out.append("PNG: the end is wrong")
    try:
        raw = zlib.decompress(packed)
    except Exception as e:
        out.append("PNG: does not unpack: %s" % e)
        return None
    if len(raw) != h * (w * 4 + 1):
        out.append("PNG: %d bytes instead of %d" % (len(raw), h * (w * 4 + 1)))
    if raw[3 + 1::w * 4 + 1][:1] not in (b"\xff", b""):
        out.append("PNG: see-through")
    seen = set()
    for y in range(0, h, max(1, h // 40)):
        row = raw[y * (w * 4 + 1) + 1:(y + 1) * (w * 4 + 1)]
        for x in range(0, w, max(1, w // 40)):
            seen.add(row[x * 4:x * 4 + 3])
    return w, h, len(seen)


def read_envelope(raw, out):
    """Sentry's rules: a line of JSON, then items: a line of JSON and "length" bytes (or up to the end of the line)"""
    end = raw.find(b"\n")
    head = load(raw if end < 0 else raw[:end], "envelope header", out)
    items, at = [], len(raw) if end < 0 else end + 1
    if not isinstance(head, dict):
        return {}, items
    if "dsn" in head:
        out.append("the header repeats the DSN")
    while at < len(raw):
        if raw[at:at + 1] == b"\n":
            at += 1
            continue
        end = raw.find(b"\n", at)
        if end < 0:
            out.append("an item header without a line end")
            break
        ih = load(raw[at:end], "item header", out)
        if not isinstance(ih, dict):
            break
        at = end + 1
        if "length" in ih:
            n = ih["length"]
            if not isinstance(n, int) or at + n > len(raw):
                out.append("item %s: length %r does not fit" % (ih.get("type"), n))
                break
            if at + n < len(raw) and raw[at + n:at + n + 1] != b"\n":
                out.append("item %s: no line end after %d bytes" % (ih.get("type"), n))
                break
        else:
            n = raw.find(b"\n", at)
            n = (len(raw) if n < 0 else n) - at
        items.append((ih, raw[at:at + n]))
        at += n + 1
    return head, items


def take(raw):
    out, short = [], []
    head, items = read_envelope(raw, out)
    has = [h.get("type") for h, _ in items]
    if ("event" in has or "feedback" in has) and not HEX32.match(str(head.get("event_id"))):
        out.append("header: bad event_id")
    if has.count("event") + has.count("feedback") > 1:
        out.append("more than one event in an envelope")
    if not items:
        out.append("an empty envelope")
    for h, body in items:
        kind = h.get("type")
        one = {"type": kind, "length": len(body)}
        if kind in ("event", "feedback"):
            one["json"] = load(body, kind, out)
            check_event(one["json"], head.get("event_id"), kind == "feedback", out)
            if len(body) > 1000000:
                out.append("the event is over 1 MB")
        elif kind == "session":
            one["json"] = load(body, kind, out)
            check_session(one["json"], out)
        elif kind == "attachment":
            one["filename"] = h.get("filename")
            one["content_type"] = h.get("content_type")
            if not h.get("filename"):
                out.append("an attachment without a name")
            one["crc"] = zlib.crc32(body) & 0xffffffff
            if h.get("content_type") == "image/png":
                one["png"] = check_png(body, out)
            elif len(body) < 200000:
                try:
                    one["text"] = body.decode("utf-8")
                except Exception:
                    pass
        else:
            out.append("unknown item %r" % kind)
        short.append(one)
    text = raw.decode("utf-8", "replace").lower()
    for m in re.findall(r"(?:[\\/]+users[\\/]+|/home/)([^\\/\"' ]+)", text):
        if m not in ("~", "public", "shared"):
            out.append("a user's folder: %s" % m)
    return {"event_id": head.get("event_id", ""), "items": short, "problems": out, "at": time.time()}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_a):
        pass

    def answer(self, code, body=b"{}", kind="application/json", more=()):
        if isinstance(body, str):
            body = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Expose-Headers", "x-sentry-error,x-sentry-rate-limits,retry-after")
        for k, v in more:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        with LOCK:
            STATE["problems"].append("a browser had to ask first (OPTIONS): GMSentry should not need that")
        self.answer(200, b"", more=[("Access-Control-Allow-Headers", "*"), ("Access-Control-Allow-Methods", "POST")])

    def do_GET(self):
        u = urlsplit(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        if u.path == "/test/reset":
            with LOCK:
                STATE.update(envelopes=[], problems=[], refused=0, mode=None)
            return self.answer(200)
        if u.path == "/test/mode":
            with LOCK:
                STATE["mode"] = {"status": int(q.get("status", 200)), "count": int(q.get("count", 1)), "limits": q.get("limits", ""), "retry": q.get("retry", ""), "delay": float(q.get("delay", 0))}
            return self.answer(200)
        if u.path == "/test/list":
            with LOCK:
                return self.answer(200, json.dumps({"envelopes": STATE["envelopes"], "problems": STATE["problems"], "refused": STATE["refused"]}))
        if u.path == "/":
            with LOCK:
                rows = "".join("<h3>%s %s</h3><pre>%s</pre>" % (html.escape(e["event_id"]), "OK" if not e["problems"] else "<b>" + html.escape(str(e["problems"])) + "</b>",
                               html.escape(json.dumps(e["items"], indent=1, ensure_ascii=False)[:20000])) for e in reversed(STATE["envelopes"][-50:]))
            return self.answer(200, "<!doctype html><meta charset=utf-8><title>Pretend Sentry</title><h1>Pretend Sentry</h1>" + rows, "text/html; charset=utf-8")
        self.answer(404)

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n)
        u = urlsplit(self.path)
        out = []
        if u.path != "/api/%s/envelope/" % PROJECT:
            out.append("wrong address " + u.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        auth = self.headers.get("X-Sentry-Auth")
        if auth:
            parts = dict(p.strip().split("=", 1) for p in auth[len("Sentry "):].split(",") if "=" in p) if auth.startswith("Sentry ") else {}
        else:
            parts = q
        if parts.get("sentry_key") != KEY or parts.get("sentry_version") != "7" or not str(parts.get("sentry_client", "")).startswith("gmsentry/"):
            out.append("bad authentication %r" % parts)
        kind = (self.headers.get("Content-Type") or "")
        if auth and kind != "application/x-sentry-envelope":
            out.append("bad content type " + kind)
        with LOCK:
            m = STATE["mode"]
            if m:
                m["count"] -= 1
                if m["count"] <= 0:
                    STATE["mode"] = None
        if m and m["delay"]:
            time.sleep(m["delay"])
        one = take(raw)
        one["problems"] = out + one["problems"]
        code = m["status"] if m else 200
        one["answer"] = code
        with LOCK:
            # like Sentry: a report that comes twice (the page closed before the answer) counts once
            again = code < 300 and one["event_id"] and any(e["event_id"] == one["event_id"] for e in STATE["envelopes"])
            if again:
                STATE["again"] = STATE.get("again", 0) + 1
            elif code < 300:
                STATE["envelopes"].append(one)
                STATE["problems"] += one["problems"]
                if SAVE:
                    SAVED[0] += 1
                    with open(os.path.join(SAVE, "%04d.envelope" % SAVED[0]), "wb") as f:
                        f.write(raw)
            else:
                STATE["refused"] += 1
        if one["problems"]:
            print("PROBLEM", one["problems"], flush=True)
        more = []
        if m and m["limits"]:
            more.append(("X-Sentry-Rate-Limits", m["limits"]))
        if m and m["retry"]:
            more.append(("Retry-After", m["retry"]))
        try:
            self.answer(code, json.dumps({"id": one["event_id"]}), more=more)
        except OSError:
            pass


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=18990)
    ap.add_argument("--save", default="")
    a = ap.parse_args()
    if a.save:
        SAVE = a.save
        os.makedirs(SAVE, exist_ok=True)
    s = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    s.daemon_threads = True
    print("pretend Sentry on http://127.0.0.1:%d   DSN http://%s@127.0.0.1:%d/%s" % (a.port, KEY, a.port, PROJECT), flush=True)
    try:
        s.serve_forever()
    except KeyboardInterrupt:
        sys.exit(0)
