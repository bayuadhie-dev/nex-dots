#!/usr/bin/env python3
"""Beam server (services/Beam.qml): a small web page for the phone, only while Beam is open.

Offers what was on the clipboard when it started and takes files and text back. Safety:
  - random address per run (96 bits); anything else is a bare 404
  - listens only on the Wi-Fi / LAN / hotspot addresses, never VPN or container networks
  - only the files that were copied can be fetched, by number, never by path
  - what arrives goes to ~/Downloads under a cleaned, unused name and is never opened
Prints one JSON object per line. Ends when stdin closes."""
import html, ipaddress, json, mimetypes, os, re, secrets, shutil, socket, subprocess, sys, threading, time, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 47800
TOKEN = secrets.token_urlsafe(12)
TEXT_MAX = 1 << 20
SPARE = 1 << 30                       # disk space always left free
SKIP = re.compile(r"^(lo|tailscale|docker|br-|veth|virbr|tun|wg|zt|vnet)")
lock = threading.Lock()


def say(**o):
    with lock:
        print(json.dumps(o), flush=True)


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, timeout=5).stdout
    except (OSError, subprocess.TimeoutExpired):
        return b""


def downloads():
    d = run("xdg-user-dir", "DOWNLOAD").decode().strip()
    return d if os.path.isdir(d) else os.path.expanduser("~")


def clipboard():
    """-> [{kind, name, size, data | path}]"""
    types = run("wl-paste", "--list-types").decode().split("\n")
    if "x-kde-passwordManagerHint" in types:
        return []                     # a password manager put it there
    if "text/uri-list" in types:
        out = []
        for u in run("wl-paste", "-n", "-t", "text/uri-list").decode("utf-8", "replace").splitlines():
            p = urllib.parse.urlparse(u.strip())
            path = urllib.parse.unquote(p.path)
            if p.scheme == "file" and os.path.isfile(path) and os.access(path, os.R_OK):
                out.append({"kind": "file", "name": os.path.basename(path), "size": os.path.getsize(path), "path": path})
        if out:
            return out[:50]
    for t, ext in (("image/png", "png"), ("image/jpeg", "jpg"), ("image/webp", "webp")):
        if t in types:
            d = run("wl-paste", "-t", t)
            if d:
                return [{"kind": "image", "name": time.strftime("clipboard-%H%M%S.") + ext, "size": len(d), "data": d}]
    d = run("wl-paste", "-n", "-t", "text") if any(t.startswith("text/") or t == "UTF8_STRING" for t in types) else b""
    d = d[:TEXT_MAX]
    return [{"kind": "text", "name": "Text", "size": len(d), "data": d}] if d.strip() else []


def ssid(dev):
    """name of the Wi-Fi this card is on, or gives out"""
    m = re.search(r"^\s*ssid (.+)$", run("iw", "dev", dev, "info").decode("utf-8", "replace"), re.M)
    return m[1].strip() if m else ""


def networks():
    out = []
    for i in json.loads(run("ip", "-j", "-4", "addr", "show", "scope", "global", "up") or b"[]"):
        n = i["ifname"]
        if SKIP.match(n) or i.get("operstate") == "DOWN":
            continue
        for a in i["addr_info"]:
            if not ipaddress.ip_address(a["local"]).is_private:
                continue
            wifi = os.path.isdir(f"/sys/class/net/{n}/wireless")
            shared = wifi and a["local"].startswith("10.42.")
            out.append({"ip": a["local"], "label": "Hotspot" if shared else "Wi-Fi" if wifi else "LAN", "wifi": ssid(n) if wifi else ""})
    return sorted(out, key=lambda x: ["Hotspot", "Wi-Fi", "LAN"].index(x["label"]))


def qr(text):
    rows = run("qrencode", "-t", "ASCII", "-m", "0", "-l", "M", text).decode().splitlines()
    return ["".join("1" if r[i] == "#" else "0" for i in range(0, len(r), 2)) for r in rows if r]


PAGE = """<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>Beam</title><style>
:root{color-scheme:dark}*{box-sizing:border-box}body{margin:0;background:#050505;color:#fff;font:16px/1.5 system-ui,sans-serif;
background-image:radial-gradient(#ffffff14 1px,transparent 1.2px);background-size:14px 14px}main{max-width:560px;margin:auto;padding:28px 20px 60px}
h1{font:700 30px ui-monospace,monospace;letter-spacing:6px;margin:0 0 28px}h2{font:12px ui-monospace,monospace;letter-spacing:1.5px;color:#9b9b9b;text-transform:uppercase;margin:32px 0 10px}
.c{background:#0e0e0e;border:1px solid #ffffff2a;border-radius:12px;padding:16px;margin-bottom:10px}pre{margin:0 0 14px;white-space:pre-wrap;overflow-wrap:anywhere;font:15px/1.5 ui-monospace,monospace;max-height:50vh;overflow:auto;user-select:all;-webkit-user-select:all}
a.b,button,label.b{display:block;width:100%;min-height:50px;padding:12px;border-radius:8px;border:1px solid #ffffff42;background:none;color:#fff;font:600 16px system-ui,sans-serif;text-align:center;text-decoration:none}
.p{background:#fff!important;color:#0a0a0a!important}textarea{width:100%;min-height:96px;background:#050505;color:#fff;border:1px solid #ffffff2a;border-radius:8px;padding:12px;font:16px system-ui,sans-serif;margin-bottom:10px}
small{color:#9b9b9b}img{max-width:100%;border-radius:8px;display:block;margin-bottom:14px}.n{overflow-wrap:anywhere;margin-bottom:10px}
progress{width:100%;height:6px;accent-color:#fff}:focus-visible{outline:2px solid #fff;outline-offset:2px}input[type=file]{position:absolute;opacity:0;width:1px;height:1px}</style>
<main><h1>BEAM</h1><h2>From the laptop</h2>__ITEMS__
<h2>To the laptop</h2><div class=c><input type=file id=f multiple><label class="b p" for=f>Send photos or files</label></div>
<div class=c><textarea id=t aria-label="Text to send" placeholder="Text or link"></textarea><button id=s>Send to the laptop's clipboard</button></div>
<div id=log role=status></div></main><script>
const log=document.getElementById('log'),t=document.getElementById('t'),f=document.getElementById('f');
function row(x){const d=document.createElement('div');d.className='c';d.textContent=x;log.prepend(d);return d}
const copy=document.getElementById('copy');if(copy)copy.onclick=()=>{const p=document.querySelector('pre'),r=document.createRange();r.selectNodeContents(p);const s=getSelection();s.removeAllRanges();s.addRange(r);copy.textContent=document.execCommand('copy')?'Copied':'Hold the text to copy it'};
document.getElementById('s').onclick=async()=>{if(!t.value.trim())return;try{const r=await fetch('text',{method:'POST',body:t.value});if(r.ok){row('Text is on the clipboard');t.value=''}else row('The laptop refused the text')}catch(e){row('No connection. Is Beam still open on the laptop?')}};
f.onchange=async()=>{for(const x of [...f.files])await new Promise(done=>{const d=row(x.name),b=document.createElement('progress');b.max=1;b.value=0;d.append(b);
const q=new XMLHttpRequest();q.open('PUT','file?name='+encodeURIComponent(x.name));q.upload.onprogress=e=>{if(e.lengthComputable)b.value=e.loaded/e.total};
q.onload=()=>{b.remove();d.textContent=q.status==200?x.name+' arrived':x.name+': '+(q.status==507?'not enough space on the laptop':'the laptop refused it');done()};
q.onerror=()=>{b.remove();d.textContent=x.name+': connection lost';done()};q.send(x)});f.value=''};
</script></html>"""


def human(n):
    for u in ("B", "KB", "MB", "GB"):
        if n < 1000 or u == "GB":
            return f"{n:.0f} {u}" if u in ("B", "KB") else f"{n:.1f} {u}"
        n /= 1024


def page():
    if not items:
        inner = "<div class=c><small>Nothing copied. Copy text, a picture or files on the laptop, then open Beam again.</small></div>"
    else:
        inner = ""
        for i, it in enumerate(items):
            name = html.escape(it["name"])
            if it["kind"] == "text":
                inner += f"<div class=c><pre>{html.escape(it['data'].decode('utf-8', 'replace'))}</pre><button class=p id=copy>Copy</button></div>"
            else:
                pic = f'<img src="get/{i}?view" alt="">' if it["kind"] == "image" else ""
                inner += f'<div class=c>{pic}<div class=n>{name} <small>{human(it["size"])}</small></div><a class="b p" href="get/{i}" download="{name}">Download</a></div>'
    return PAGE.replace("__ITEMS__", inner).encode()


def clean(name):
    name = os.path.basename(name.replace("\\", "/"))
    name = "".join(c for c in name if c.isprintable() and c not in '/<>:"|?*').strip().lstrip(".")
    stem, ext = os.path.splitext(name)
    return (stem[:120] or "file") + ext[:16]


def reserve(name):
    """create an unused file in Downloads; never overwrites"""
    stem, ext = os.path.splitext(clean(name))
    for n in range(1000):
        p = os.path.join(target, stem + (f" ({n})" if n else "") + ext)
        try:
            return p, os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
        except FileExistsError:
            continue
    raise OSError("no free name")


class H(BaseHTTPRequestHandler):
    server_version, sys_version, timeout = "Beam", "", 30

    def log_message(self, *a):
        pass

    def log_request(self, code="-", size="-"):
        code = int(code)
        if code != 200:
            # never the address itself: it holds the secret
            tls = getattr(self, "raw_requestline", b"")[:1] == b"\x16"
            say(ev="refused", who=self.client_address[0], code=code, why="https" if tls else "")

    def reply(self, code, body=b"", kind="text/plain; charset=utf-8", **more):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.common()
        for k, v in more.items():
            self.send_header(k.replace("_", "-"), v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def common(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Content-Security-Policy", "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'")

    def route(self):
        u = urllib.parse.urlsplit(self.path)
        parts = u.path.split("/", 2)
        if len(parts) < 3 or not secrets.compare_digest(parts[1].encode("utf-8", "replace"), TOKEN.encode()):
            return None, None
        return parts[2], u.query

    def do_GET(self):
        what, query = self.route()
        if what == "":
            say(ev="visit", who=self.client_address[0])
            return self.reply(200, page(), "text/html; charset=utf-8")
        m = re.fullmatch(r"get/(\d{1,3})", what or "")
        if not m or int(m[1]) >= len(items) or items[int(m[1])]["kind"] == "text":
            return self.reply(404)
        it = items[int(m[1])]
        if query == "view":
            return self.reply(200, it["data"], mimetypes.guess_type(it["name"])[0]) if it["kind"] == "image" else self.reply(404)
        attach = "attachment; filename*=UTF-8''" + urllib.parse.quote(it["name"], safe="")
        if "data" in it:
            self.reply(200, it["data"], "application/octet-stream", Content_Disposition=attach)
        else:
            try:
                f = open(it["path"], "rb")
            except OSError:
                return self.reply(404)
            with f, busy():
                size = os.fstat(f.fileno()).st_size
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(size))
                self.send_header("Content-Disposition", attach)
                self.common()
                self.end_headers()
                shutil.copyfileobj(f, self.wfile, 1 << 18)
        say(ev="sent", name=it["name"], size=it["size"])

    def length(self):
        try:
            return int(self.headers.get("Content-Length", ""))
        except ValueError:
            return -1

    def do_POST(self):
        self.close_connection = True
        if self.route()[0] != "text":
            return self.reply(404)
        n = self.length()
        if not 0 < n <= TEXT_MAX:
            return self.reply(413)
        body = self.rfile.read(n)
        try:
            body.decode("utf-8")
        except UnicodeDecodeError:
            return self.reply(400)
        # wl-copy stays behind to serve the clipboard: do not hold its output
        subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"], input=body, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        say(ev="text", size=n)
        self.reply(200)

    def do_PUT(self):
        self.close_connection = True
        what, query = self.route()
        if what != "file":
            return self.reply(404)
        n = self.length()
        if n < 0:
            return self.reply(411)
        if n > shutil.disk_usage(target).free - SPARE:
            return self.reply(507)
        name = urllib.parse.parse_qs(query).get("name", ["file"])[0]
        path, fd = reserve(name)
        left = n
        try:
            with busy(), os.fdopen(fd, "wb") as f:
                while left > 0:
                    b = self.rfile.read(min(left, 1 << 18))
                    if not b:
                        break
                    f.write(b)
                    left -= len(b)
        except OSError:
            pass
        if left:
            os.unlink(path)           # our own half-finished file
            say(ev="failed", name=os.path.basename(path))
            return
        say(ev="got", name=os.path.basename(path), size=n, path=path)
        self.reply(200)


class busy:
    count = 0

    def __enter__(self):
        with lock:
            busy.count += 1
        say(ev="busy", n=busy.count)

    def __exit__(self, *a):
        with lock:
            busy.count -= 1
        say(ev="busy", n=busy.count)


class Server(ThreadingHTTPServer):
    daemon_threads = True
    known = set()

    def verify_request(self, request, client):
        # reached the laptop at all? tells a blocked port from a page that fails
        if client[0] not in Server.known:
            Server.known.add(client[0])
            say(ev="knock", who=client[0])
        return True

    def handle_error(self, *a):
        pass


target = downloads()
items = clipboard()
nets = []
for net in networks():
    try:
        s = Server((net["ip"], PORT), H)
    except OSError as e:
        say(ev="error", text=f"{net['label']}: {e.strerror}")
        continue
    threading.Thread(target=s.serve_forever, daemon=True).start()
    url = f"http://{net['ip']}:{PORT}/{TOKEN}/"
    nets.append({**net, "url": url, "qr": qr(url)})
offer = [{"kind": i["kind"], "name": i["name"], "size": i["size"],
          "peek": i["data"][:200].decode("utf-8", "replace") if i["kind"] == "text" else ""} for i in items]
say(ev="ready", nets=nets, items=offer, port=PORT)
sys.stdin.read()
