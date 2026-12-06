#!/usr/bin/env python3
"""Screenshots and screen recordings through xdg-desktop-portal (Wayland: GNOME, KDE, others).

  portal-capture.py screenshot -o shot.png [--interactive]
  portal-capture.py window-shot -o win.png [--reselect]
  portal-capture.py record -o clip.mp4 [--seconds 10] [--window] [--no-cursor] [--fps 30]
                           [--audio system|mic] [--reselect]

screenshot   whole screen. Usually no dialog when run from the user's terminal; if the desktop
             refuses, falls back to a frame from screen casting (--via-screencast forces that).
             --interactive opens the desktop's own picker (region / window / screen).
window-shot  one frame of a window chosen in the desktop's picker; with "Remember" ticked, later
             runs reuse the choice (restore token) without asking while the window exists.
record       screen (or --window) to .mp4 (H.264), .webm (VP8) or .mkv (H.264) until --seconds pass
             or Ctrl+C / SIGTERM. --audio adds what is playing (system) or the microphone (mic).
             The first run shows the picker; the choice is remembered (restore token).
All commands: --timeout (seconds to wait for a dialog, default 120). PORTAL_CAPTURE_DEBUG=1 prints
what the portal returns; PORTAL_CAPTURE_APP_ID overrides the registered app ID.

Needs: python3-gi (Gio), and for window-shot/record GStreamer with pipewiresrc
(gstreamer1.0-pipewire) and x264enc (gstreamer1.0-plugins-ugly) or vp8enc (-good).
Prints the output path on success. Exit codes: 0 ok, 1 cancelled/denied by the user, 2 error.
"""

import argparse
import os
import random
import shutil
import signal
import string
import sys
import time
import urllib.parse
from pathlib import Path

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

T_START = time.monotonic()
APP_ID = os.environ.get("PORTAL_CAPTURE_APP_ID", "io.github.petrisi.qwenlake")
PORTAL = "org.freedesktop.portal.Desktop"
PATH = "/org/freedesktop/portal/desktop"
TOKEN_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local" / "state")) / "qwenlake" / "screencast"


class Cancelled(Exception):
    pass


def die(msg, code=2):
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(code)


class Portal:
    def __init__(self, register=True):
        # A private connection: app-ID registration must be the first portal call on a connection.
        try:
            addr = Gio.dbus_address_get_for_bus_sync(Gio.BusType.SESSION, None)
            self.bus = Gio.DBusConnection.new_for_address_sync(
                addr, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None
            )
        except GLib.Error as e:
            die(f"no D-Bus session bus ({e.message}); run inside the user's desktop session")
        self.sender = self.bus.get_unique_name()[1:].replace(".", "_")
        self.loop = GLib.MainLoop()
        self.registered = self._register() if register else False

    def _register(self):
        """Give this unsandboxed process an app ID (xdg-desktop-portal >= 1.19 host Registry).

        Without one the desktop cannot remember permissions or screen-cast choices for it. The ID
        must match an installed .desktop file; a hidden one is created on first use.
        """
        desktop = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local" / "share")) / "applications" / f"{APP_ID}.desktop"
        if not desktop.exists():
            try:
                desktop.parent.mkdir(parents=True, exist_ok=True)
                desktop.write_text(
                    "[Desktop Entry]\nType=Application\nName=qwenlake\n"
                    "Comment=Screen capture for the qwenlake agent (xdg-desktop-portal identity)\n"
                    "Exec=qwenlake\nTerminal=true\nNoDisplay=true\n"
                )
                print(f"note: created {desktop} so the desktop can remember capture permissions", file=sys.stderr)
            except OSError:
                return False
        try:
            self.bus.call_sync(PORTAL, PATH, "org.freedesktop.host.portal.Registry", "Register", GLib.Variant("(sa{sv})", (APP_ID, {})), None, Gio.DBusCallFlags.NONE, -1, None)
            return True
        except GLib.Error as e:
            if os.environ.get("PORTAL_CAPTURE_DEBUG"):
                print(f"debug: Registry.Register failed: {e.message}", file=sys.stderr)
            return False

    def _token(self):
        return "qwenlake_" + "".join(random.choices(string.ascii_lowercase + string.digits, k=10))

    def request(self, iface, method, args_fn, timeout=180, raise_denied=False):
        """Call a portal method that answers through a Request object; return its results dict.

        args_fn(handle_token) builds the GLib.Variant parameters. Raises Cancelled on user cancel.
        """
        token = self._token()
        handle = f"/org/freedesktop/portal/desktop/request/{self.sender}/{token}"
        result = {}

        def on_response(_conn, _sender, _path, _iface, _signal, params):
            code, results = params.unpack()
            result["code"] = code
            result["results"] = results
            self.loop.quit()

        sub = self.bus.signal_subscribe(PORTAL, "org.freedesktop.portal.Request", "Response", handle, None, Gio.DBusSignalFlags.NO_MATCH_RULE, on_response)
        try:
            self.bus.call_sync(PORTAL, PATH, iface, method, args_fn(token), None, Gio.DBusCallFlags.NONE, -1, None)
        except GLib.Error as e:
            self.bus.signal_unsubscribe(sub)
            die(f"{iface}.{method}: {e.message}")
        GLib.timeout_add_seconds(timeout, self.loop.quit)
        self.loop.run()
        self.bus.signal_unsubscribe(sub)
        if "code" not in result:
            die(f"no answer from the portal within {timeout} s (is a permission dialog waiting on screen?)")
        if result["code"] == 1:
            raise Cancelled()
        if result["code"] != 0 and raise_denied:
            raise Cancelled()
        if result["code"] != 0:
            die(f"{method} failed (portal response {result['code']}); the permission may have been denied earlier "
                "(GNOME: Settings → Apps → the terminal app → Screenshots / Screen sharing)", 1)
        return result["results"]

    def version(self, iface):
        try:
            v = self.bus.call_sync(PORTAL, PATH, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (iface, "version")), None, Gio.DBusCallFlags.NONE, -1, None)
            return v.unpack()[0]
        except GLib.Error:
            return 0

    def prop(self, iface, name):
        try:
            v = self.bus.call_sync(PORTAL, PATH, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (iface, name)), None, Gio.DBusCallFlags.NONE, -1, None)
            return v.unpack()[0]
        except GLib.Error:
            return None


def save_from_uri(uri, out):
    src = Path(urllib.parse.unquote(urllib.parse.urlparse(uri).path))
    out = Path(out).expanduser().resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    if src.resolve() != out:
        shutil.move(str(src), out)  # the portal saves into ~/Pictures/...; move it out of the user's folder
    return out


def cmd_screenshot(a):
    # 1. Screenshot portal as the calling terminal (GNOME grants non-interactive shots to host apps
    #    it trusts, or asks once). 2. If refused: one frame of the screen through ScreenCast, which
    #    shows the screen picker once and then reuses the remembered choice.
    if a.via_screencast:
        return grab_frame(a, "monitor")
    p = Portal(register=False)
    if not p.version("org.freedesktop.portal.Screenshot"):
        die("the Screenshot portal is not available (install xdg-desktop-portal and the desktop's backend, e.g. xdg-desktop-portal-gnome)")
    try:
        res = p.request(
            "org.freedesktop.portal.Screenshot",
            "Screenshot",
            lambda t: GLib.Variant("(sa{sv})", ("", {"handle_token": GLib.Variant("s", t), "interactive": GLib.Variant("b", a.interactive)})),
            timeout=a.timeout,
            raise_denied=not a.interactive,
        )
        uri = res.get("uri")
        if not uri:
            die("the portal returned no image")
        print(save_from_uri(uri, a.output))
        return
    except Cancelled:
        if a.interactive:
            die("cancelled or denied by the user", 1)
    print("note: screenshot permission refused; capturing a frame of the screen via screen casting instead", file=sys.stderr)
    grab_frame(a, "monitor")


# ------------------------------------------------------------------ screencast

SC = "org.freedesktop.portal.ScreenCast"


def token_file(kind):
    return TOKEN_DIR / f"restore-{kind}.token"


def start_cast(p, kind, cursor, reselect, timeout):
    """Open a ScreenCast session for a monitor or window; return (session, node_id, fd, size)."""
    if not p.version(SC):
        die("the ScreenCast portal is not available (install xdg-desktop-portal and the desktop's backend)")
    sess = p.request(SC, "CreateSession", lambda t: GLib.Variant("(a{sv})", ({"handle_token": GLib.Variant("s", t), "session_handle_token": GLib.Variant("s", p._token())},)), timeout)
    session = sess["session_handle"]
    types = 2 if kind == "window" else 1
    avail_cursor = p.prop(SC, "AvailableCursorModes") or 1
    cursor_mode = 2 if (cursor and avail_cursor & 2) else 1  # 2 = embedded, 1 = hidden
    opts = {
        "handle_token": None,
        "types": GLib.Variant("u", types),
        "multiple": GLib.Variant("b", False),
        "cursor_mode": GLib.Variant("u", cursor_mode),
    }
    tf = token_file(kind)
    if p.version(SC) >= 4:
        opts["persist_mode"] = GLib.Variant("u", 2)  # remember until revoked
        if tf.exists() and not reselect:
            opts["restore_token"] = GLib.Variant("s", tf.read_text().strip())

    def sel(t):
        o = dict(opts)
        o["handle_token"] = GLib.Variant("s", t)
        return GLib.Variant("(oa{sv})", (session, o))

    try:
        p.request(SC, "SelectSources", sel, timeout)
        started = p.request(SC, "Start", lambda t: GLib.Variant("(osa{sv})", (session, "", {"handle_token": GLib.Variant("s", t)})), timeout)
    except Cancelled:
        die("cancelled or denied by the user", 1)
    if os.environ.get("PORTAL_CAPTURE_DEBUG"):
        print(f"debug: stream ready after {time.monotonic() - T_START:.1f}s", file=sys.stderr)
        print(f"debug: app id registered={p.registered} ScreenCast v{p.version(SC)} select={ {k: v for k, v in opts.items() if k != 'handle_token'} } start results={ {k: (v if k != 'restore_token' else '<token>') for k, v in started.items()} }", file=sys.stderr)
    if started.get("restore_token"):
        TOKEN_DIR.mkdir(parents=True, exist_ok=True)
        tf.write_text(started["restore_token"])
    streams = started.get("streams") or []
    if not streams:
        die("the portal returned no stream")
    node_id, props = streams[0]
    size = props.get("size")
    ret, fds = p.bus.call_with_unix_fd_list_sync(PORTAL, PATH, SC, "OpenPipeWireRemote", GLib.Variant("(oa{sv})", (session, {})), GLib.VariantType.new("(h)"), Gio.DBusCallFlags.NONE, -1, None, None)
    fd = fds.get(ret.unpack()[0])
    return session, node_id, fd, size


def close_session(p, session):
    try:
        p.bus.call_sync(PORTAL, session, "org.freedesktop.portal.Session", "Close", None, None, Gio.DBusCallFlags.NONE, -1, None)
    except GLib.Error:
        pass


def gst():
    try:
        gi.require_version("Gst", "1.0")
        from gi.repository import Gst
    except (ValueError, ImportError):
        die("GStreamer Python bindings missing (Debian/Ubuntu: gir1.2-gstreamer-1.0)")
    Gst.init(None)
    if not Gst.ElementFactory.find("pipewiresrc"):
        die("GStreamer pipewiresrc missing (Debian/Ubuntu: gstreamer1.0-pipewire; Fedora: pipewire-gstreamer)")
    return Gst


def run_pipeline(Gst, desc, seconds):
    try:
        pipe = Gst.parse_launch(desc)
    except GLib.Error as e:
        return f"GStreamer pipeline: {e.message}"
    bus = pipe.get_bus()
    pipe.set_state(Gst.State.PLAYING)
    stop = {"eos_sent": False}

    def send_eos(*_):
        if not stop["eos_sent"]:
            stop["eos_sent"] = True
            pipe.send_event(Gst.Event.new_eos())

    signal.signal(signal.SIGINT, send_eos)
    signal.signal(signal.SIGTERM, send_eos)
    deadline = time.monotonic() + seconds if seconds else None
    eos_at = None
    err = None
    while True:
        msg = bus.timed_pop_filtered(100 * Gst.MSECOND, Gst.MessageType.EOS | Gst.MessageType.ERROR)
        if msg is not None:
            if msg.type == Gst.MessageType.ERROR:
                e, dbg = msg.parse_error()
                err = f"{e.message} ({dbg})" if dbg else e.message
            break
        if deadline and time.monotonic() >= deadline:
            send_eos()
            deadline = None
        if stop["eos_sent"] and eos_at is None:
            eos_at = time.monotonic()
        if eos_at and time.monotonic() - eos_at > 10:
            err = "pipeline did not finish within 10 s after stopping; the file may be incomplete"
            break
    pipe.set_state(Gst.State.NULL)
    return err


def cmd_window_shot(a):
    grab_frame(a, "window")


def grab_frame(a, kind):
    Gst = gst()
    p = Portal()
    session, node, fd, _ = start_cast(p, kind, cursor=False, reselect=getattr(a, "reselect", False), timeout=a.timeout)
    out = Path(a.output).expanduser().resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    # PipeWire sends a frame when the stream starts and then only when the content changes, so an
    # idle window may send just one. Take the first frame, then keep the newest one arriving within
    # 0.3 s (a fresh stream can start with a partial frame).
    pipe = Gst.parse_launch(f"pipewiresrc fd={fd} path={node} ! videoconvert ! pngenc snapshot=false ! appsink name=sink sync=false max-buffers=1 drop=true")
    sink = pipe.get_by_name("sink")
    t0 = time.monotonic()
    pipe.set_state(Gst.State.PLAYING)
    sample = sink.emit("try-pull-sample", 10 * Gst.SECOND)
    settle = time.monotonic() + 0.3
    while sample is not None:
        left = settle - time.monotonic()
        if left <= 0:
            break
        newer = sink.emit("try-pull-sample", int(left * Gst.SECOND))
        if newer is None:
            break
        sample = newer
    err = None
    if sample is None:
        msg = pipe.get_bus().pop_filtered(Gst.MessageType.ERROR)
        err = msg.parse_error()[0].message if msg else "no frame within 10 s"
    pipe.set_state(Gst.State.NULL)
    close_session(p, session)
    if os.environ.get("PORTAL_CAPTURE_DEBUG"):
        print(f"debug: frame took {time.monotonic() - t0:.1f}s", file=sys.stderr)
    if sample is None:
        die(f"no frame captured: {err}")
    buf = sample.get_buffer()
    out.write_bytes(buf.extract_dup(0, buf.get_size()))
    print(out)


def cmd_record(a):
    Gst = gst()
    out = Path(a.output).expanduser().resolve()
    ext = out.suffix.lower()
    if ext not in (".mp4", ".webm", ".mkv"):
        die("output must end in .mp4, .webm or .mkv")
    has = Gst.ElementFactory.find
    if ext == ".webm":
        if not has("vp8enc"):
            die("vp8enc missing (gstreamer1.0-plugins-good)")
        venc, mux = "vp8enc deadline=1 cpu-used=8 end-usage=cq cq-level=10", "webmmux name=mux"
    else:
        h264 = next((e for e in ("x264enc", "openh264enc", "vah264enc") if has(e)), None)
        if not h264:
            die("no H.264 encoder (install gstreamer1.0-plugins-ugly for x264enc) — or record to .webm")
        encs = {"x264enc": "x264enc tune=zerolatency speed-preset=veryfast", "openh264enc": "openh264enc", "vah264enc": "vah264enc"}
        mux = "mp4mux name=mux faststart=true" if ext == ".mp4" else "matroskamux name=mux"
        # x264enc can feed mp4mux directly (h264parse is in plugins-bad, often not installed).
        parse = " ! h264parse" if has("h264parse") else ""
        venc = f"{encs[h264]} ! video/x-h264,profile=high{parse}"
    audio = ""
    if a.audio:
        if not has("pulsesrc"):
            die("audio needs pulsesrc (gstreamer1.0-pulseaudio) and a PulseAudio/PipeWire sound server")
        # PipeWire's PulseAudio layer: @DEFAULT_MONITOR@ = what is playing; no device = default microphone.
        dev = ' device="@DEFAULT_MONITOR@"' if a.audio == "system" else ""
        if ext == ".mp4" and has("avenc_aac"):
            aenc = "avenc_aac" + (" ! aacparse" if has("aacparse") else "")
        elif has("opusenc"):
            aenc = "opusenc"
        else:
            die("no audio encoder (gstreamer1.0-libav for AAC, or gstreamer1.0-plugins-base for Opus)")
        audio = f" pulsesrc{dev} do-timestamp=true ! audioconvert ! audioresample ! queue ! {aenc} ! mux."
    p = Portal()
    session, node, fd, size = start_cast(p, "window" if a.window else "monitor", cursor=not a.no_cursor, reselect=a.reselect, timeout=a.timeout)
    out.parent.mkdir(parents=True, exist_ok=True)
    # Even dimensions are required by most H.264 profiles.
    desc = (
        f"{mux} ! filesink location=\"{out}\" "
        f"pipewiresrc fd={fd} path={node} do-timestamp=true keepalive-time=1000 ! videoconvert ! videorate ! "
        f"video/x-raw,format=I420,framerate={a.fps}/1 ! videoscale ! video/x-raw,pixel-aspect-ratio=1/1 ! queue ! {venc} ! mux.{audio}"
    )
    what = ("window" if a.window else "screen") + (f" + {a.audio} audio" if a.audio else "")
    print(f"recording {what}{f' for {a.seconds} s' if a.seconds else ' (Ctrl+C to stop)'} …", file=sys.stderr)
    err = run_pipeline(Gst, desc, a.seconds)
    close_session(p, session)
    if err or not out.exists() or out.stat().st_size == 0:
        die(f"recording failed: {err or 'empty file'}")
    print(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("screenshot", help="whole screen (or --interactive picker)")
    s.add_argument("-o", "--output", required=True)
    s.add_argument("--interactive", action="store_true")
    s.add_argument("--via-screencast", action="store_true", help="grab a frame through screen casting (when the Screenshot portal is refused)")
    s.add_argument("--timeout", type=int, default=120)
    w = sub.add_parser("window-shot", help="one frame of a window chosen in the picker (remembered)")
    w.add_argument("-o", "--output", required=True)
    w.add_argument("--reselect", action="store_true", help="show the picker again")
    w.add_argument("--timeout", type=int, default=120)
    r = sub.add_parser("record", help="record the screen or a window")
    r.add_argument("-o", "--output", required=True)
    r.add_argument("--seconds", type=float, default=0, help="stop after this many seconds (default: Ctrl+C)")
    r.add_argument("--window", action="store_true")
    r.add_argument("--no-cursor", action="store_true")
    r.add_argument("--fps", type=int, default=30)
    r.add_argument("--audio", choices=["system", "mic"], help="add what is playing (system) or the microphone (mic)")
    r.add_argument("--reselect", action="store_true", help="show the picker again")
    r.add_argument("--timeout", type=int, default=120)
    a = ap.parse_args()
    {"screenshot": cmd_screenshot, "window-shot": cmd_window_shot, "record": cmd_record}[a.cmd](a)


if __name__ == "__main__":
    main()
