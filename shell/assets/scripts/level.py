#!/usr/bin/env python3
"""Live level (0-1) of one PipeWire playback stream, 20 lines a second: level.py <node id>.
Quickshell's own peak monitor cannot read streams with unknown channels (Spotify).
Nothing is kept. dont-fallback: if the stream is gone it must not listen to the microphone."""
import array, json, signal, subprocess, sys

node = int(sys.argv[1])
dump = json.loads(subprocess.run(["pw-dump", str(node)], capture_output=True, text=True).stdout or "[]")
props = next((o["info"]["props"] for o in dump if o["id"] == node), {})
if props.get("media.class") != "Stream/Output/Audio":
    sys.exit(1)
rec = subprocess.Popen(["pw-record", "--raw", "--rate", "8000", "--channels", "1", "--format", "s16", "--latency", "50ms",
                        "--target", str(props["object.serial"]), "-P",
                        '{ node.dont-fallback = true node.dont-reconnect = true stream.monitor = true node.name = "nex-level" }',
                        "-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
signal.signal(signal.SIGTERM, lambda *_: (rec.kill(), sys.exit(0)))
try:
    while chunk := rec.stdout.read(800):
        a = array.array("h", chunk[:len(chunk) // 2 * 2])
        print(round(max(map(abs, a), default=0) / 32768, 4), flush=True)
finally:
    rec.kill()
