#!/usr/bin/env python3
"""Inspect and drive desktop applications through AT-SPI (the Linux accessibility API).

Works on Wayland and X11 without synthetic input: buttons are pressed and text is set through
the accessibility API, the way screen readers do it.

  atspi-tool.py apps                                   applications on the accessibility bus
  atspi-tool.py tree   APP [--depth 40] [--all]        widget tree with paths, roles, names, actions
  atspi-tool.py find   APP [selector]                  matching elements
  atspi-tool.py do     APP [selector] [--action click] invoke an action (press a button, toggle, …)
  atspi-tool.py set-text APP [selector] --value TEXT   replace the text of an editable field
  atspi-tool.py read   APP [selector]                  name, text, value and states
  atspi-tool.py wait   APP [selector] [--until-text T] [--state S] [--gone] [--timeout 10]
  atspi-tool.py focus  APP [selector]                  give keyboard focus
  atspi-tool.py status [--enable | --disable]          session-wide accessibility switch (what screen
                                                       readers set; makes Qt and Chromium expose themselves)

APP: application name as listed by `apps` (case-insensitive substring), pid:<number>, or
     title:<text> (an application with a window whose title contains <text>; use it for apps
     that register without a name, e.g. Chromium/Electron).
Selector (combine freely; all must match; the first match is used unless --index N):
  --role ROLE         e.g. button, "toggle button", text, entry, label, "check box",
                      "menu item", "page tab", "combo box", frame, dialog ("push button" = button)
  --name NAME         exact accessible name      --name-contains TEXT   substring (case-insensitive)
  --text TEXT         substring of the element's text content
  --path 0/2/1        tree path printed by `tree` (from the application object)
  --showing           only elements currently shown on screen
  --inside ROLE[:NAME] search only inside the first element with that role (and name substring),
                      e.g. --inside dialog, --inside "dialog:Error", --inside "frame:Settings".
                      Use it when a name repeats (GTK titlebar "Close" vs. a dialog's "Close").
--json prints machine-readable output. Exit codes: 0 ok, 1 not found / condition not met, 2 error.
Needs python3-gi with the Atspi typelib (Debian/Ubuntu: gir1.2-atspi-2.0).
"""

import argparse
import json
import re
import sys
import time

try:
    import gi

    gi.require_version("Atspi", "2.0")
    from gi.repository import Atspi, GLib
except (ImportError, ValueError):
    print("error: AT-SPI Python bindings missing (Debian/Ubuntu: python3-gi gir1.2-atspi-2.0; Fedora: python3-gobject at-spi2-core)", file=sys.stderr)
    sys.exit(2)

import warnings

warnings.filterwarnings("ignore", category=DeprecationWarning)

STATES = {
    "showing": Atspi.StateType.SHOWING,
    "visible": Atspi.StateType.VISIBLE,
    "enabled": Atspi.StateType.ENABLED,
    "sensitive": Atspi.StateType.SENSITIVE,
    "focused": Atspi.StateType.FOCUSED,
    "focusable": Atspi.StateType.FOCUSABLE,
    "checked": Atspi.StateType.CHECKED,
    "pressed": Atspi.StateType.PRESSED,
    "selected": Atspi.StateType.SELECTED,
    "expanded": Atspi.StateType.EXPANDED,
    "editable": Atspi.StateType.EDITABLE,
    "active": Atspi.StateType.ACTIVE,
    "busy": Atspi.StateType.BUSY,
}
MAX_NODES = 20000


def die(msg, code=2):
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(code)


def safe(f, default=None):
    try:
        return f()
    except (GLib.Error, Exception):  # dead or busy objects raise; treat as missing
        return default


def apps():
    d = Atspi.get_desktop(0)
    out = []
    for i in range(safe(d.get_child_count, 0)):
        a = safe(lambda: d.get_child_at_index(i))
        if a is not None:
            out.append(a)
    return out


def windows_of(a):
    return [safe(w.get_name, "") or "" for w in (safe(lambda: a.get_child_at_index(i)) for i in range(safe(a.get_child_count, 0))) if w is not None]


def app_matches(a, spec):
    if spec.startswith("pid:"):
        return safe(a.get_process_id) == int(spec[4:])
    if spec.startswith("title:"):
        return any(spec[6:].lower() in w.lower() for w in windows_of(a))
    return spec.lower() in (safe(a.get_name, "") or "").lower()


def find_app(spec):
    if spec.startswith("title:"):
        for a in apps():
            if app_matches(a, spec):
                return a
        die(f'no application has a window titled like "{spec[6:]}" (see `apps`)', 1)
    if spec.startswith("pid:"):
        pid = int(spec[4:])
        for a in apps():
            if safe(a.get_process_id) == pid:
                return a
        die(f"no application with pid {pid} on the accessibility bus (see `apps`)", 1)
    matches = [a for a in apps() if spec.lower() in (safe(a.get_name, "") or "").lower()]
    exact = [a for a in matches if (safe(a.get_name, "") or "").lower() == spec.lower()]
    if exact:
        return exact[0]
    if matches:
        return matches[0]
    die(f'no application "{spec}" on the accessibility bus. Running apps: {", ".join(sorted(set(safe(a.get_name, "?") or "?" for a in apps())))}. '
        "If the app runs but is missing, its accessibility is off (see the skill: GTK3/Qt/Electron settings).", 1)


def iface(n):
    return safe(n.get_interfaces, []) or []


def actions(n):
    if "Action" not in iface(n):
        return []
    return [safe(lambda: Atspi.Action.get_action_name(n, i), "") for i in range(safe(lambda: Atspi.Action.get_n_actions(n), 0))]


def text_of(n):
    if "Text" not in iface(n):
        return None
    cnt = safe(lambda: Atspi.Text.get_character_count(n), 0)
    return safe(lambda: Atspi.Text.get_text(n, 0, cnt), "")


def value_of(n):
    if "Value" not in iface(n):
        return None
    return safe(lambda: Atspi.Value.get_current_value(n))


def states(n):
    ss = safe(n.get_state_set)
    if ss is None:
        return []
    return [k for k, v in STATES.items() if ss.contains(v)]


def walk(node, path=(), depth=0, max_depth=40, counter=None):
    counter = counter if counter is not None else [0]
    if counter[0] > MAX_NODES or depth > max_depth:
        return
    counter[0] += 1
    yield node, path, depth
    for i in range(safe(node.get_child_count, 0)):
        c = safe(lambda: node.get_child_at_index(i))
        if c is not None:
            yield from walk(c, path + (i,), depth + 1, max_depth, counter)


def describe(n, path):
    d = {
        "path": "/".join(map(str, path)),
        "role": safe(n.get_role_name, "?"),
        "name": safe(n.get_name, "") or "",
        "actions": actions(n),
        "states": states(n),
    }
    t = text_of(n)
    if t:
        d["text"] = t
    v = value_of(n)
    if v is not None:
        d["value"] = v
    desc = safe(n.get_description, "")
    if desc:
        d["description"] = desc
    return d


def line(d):
    s = f'[{d["role"]}] {d["name"]!r}'
    if d.get("text") and d["text"] != d["name"]:
        t = d["text"].replace("\n", "⏎")
        s += f" text={t[:80]!r}"
    if "value" in d:
        s += f" value={d['value']}"
    if d["actions"]:
        s += f" actions={','.join(d['actions'])}"
    st = [x for x in d["states"] if x in ("focused", "checked", "pressed", "selected", "expanded", "editable")]
    if d["actions"] and "sensitive" not in d["states"] and "enabled" not in d["states"]:
        st.append("disabled")
    if st:
        s += f" ({','.join(st)})"
    return f'{d["path"] or "."}  {s}'


ROLE_ALIASES = {"push button": "button", "entry": "entry", "textbox": "text"}


def norm_role(r):
    r = (r or "").lower().replace("_", " ")
    return ROLE_ALIASES.get(r, r)


def matches(n, a):
    if a.role and norm_role(safe(n.get_role_name, "")) != norm_role(a.role):
        return False
    name = safe(n.get_name, "") or ""
    if a.name is not None and name != a.name:
        return False
    if a.name_contains and a.name_contains.lower() not in name.lower():
        return False
    if a.text and a.text not in (text_of(n) or ""):
        return False
    if a.showing and not safe(lambda: n.get_state_set().contains(Atspi.StateType.SHOWING), False):
        return False
    return True


def select(app, a, need=True):
    if a.path:
        node = app
        for part in a.path.strip("/").split("/"):
            node = safe(lambda: node.get_child_at_index(int(part)))
            if node is None:
                if need:
                    die(f"path {a.path} not found (the tree changed? run `tree` again)", 1)
                return []
        return [(node, tuple(int(p) for p in a.path.strip("/").split("/")))]
    root, prefix = app, ()
    if a.inside:
        role, _, name = a.inside.partition(":")
        scope = next(((n, p) for n, p, _ in walk(app) if p and norm_role(safe(n.get_role_name, "")) == norm_role(role)
                      and name.lower() in (safe(n.get_name, "") or "").lower()), None)
        if scope is None:
            if need:
                die(f"no {a.inside!r} element to search inside (check with `find` or `tree`)", 1)
            return []
        root, prefix = scope
    found = [(n, prefix + p) for n, p, _ in walk(root) if p and matches(n, a)]
    if not found and need:
        die("no element matches the selector (check with `find` or `tree`)", 1)
    return found


def pick(app, a):
    found = select(app, a)
    if a.index >= len(found):
        die(f"only {len(found)} match(es); --index {a.index} is out of range", 1)
    return found[a.index]


def out(a, data, text):
    print(json.dumps(data, ensure_ascii=False, indent=1) if a.json else text)


def cmd_apps(a):
    rows = []
    for x in apps():
        rows.append({"name": safe(x.get_name, "") or "", "pid": safe(x.get_process_id), "windows": [safe(w.get_name, "") for w in (safe(lambda: x.get_child_at_index(i)) for i in range(safe(x.get_child_count, 0))) if w is not None]})
    out(a, rows, "\n".join(f'{r["name"]!r} pid={r["pid"]} windows={r["windows"]}' for r in rows))


def cmd_tree(a):
    app = find_app(a.app)
    rows = []
    for n, p, depth in walk(app, max_depth=a.depth):
        d = describe(n, p)
        interesting = a.all or d["name"] or d.get("text") or d["actions"] or d.get("value") is not None or depth <= 1
        if interesting:
            d["depth"] = depth
            rows.append(d)
    out(a, rows, "\n".join("  " * min(r["depth"], 12) + line(r) for r in rows))


def cmd_find(a):
    app = find_app(a.app)
    found = select(app, a, need=False)
    rows = [describe(n, p) for n, p in found[: a.limit]]
    if not rows:
        print("no matches", file=sys.stderr)
        sys.exit(1)
    out(a, rows, "\n".join(line(r) for r in rows) + (f"\n… {len(found) - a.limit} more" if len(found) > a.limit else ""))


def cmd_do(a):
    app = find_app(a.app)
    n, p = pick(app, a)
    acts = actions(n)
    if not acts:
        die(f"{line(describe(n, p))} has no actions; try `focus` + keyboard input, or a parent/child element", 1)
    low = [x.lower() for x in acts]
    want = (a.action or next((x for x in ("click", "press", "activate", "toggle", "jump") if x in low), low[0])).lower()
    if want not in low:
        die(f"action {want!r} not available; actions: {', '.join(acts)}", 1)
    # Describe first: after the action the element may be busy (a modal dialog's loop) or gone.
    before = describe(n, p)
    ok = safe(lambda: Atspi.Action.do_action(n, low.index(want)), False)
    if not ok:
        die(f"action {want!r} failed", 2)
    out(a, {"done": want, **before}, f"{want}: {line(before)}")


def cmd_set_text(a):
    app = find_app(a.app)
    n, p = pick(app, a)
    if "EditableText" not in iface(n):
        die(f"{line(describe(n, p))} does not accept text through AT-SPI (web content in Chromium/Electron "
            "is like this): `focus` it, then type with a keyboard tool (xdotool / wtype / the portal)", 1)
    ok = safe(lambda: Atspi.EditableText.set_text_contents(n, a.value), False)
    if not ok:
        die("setting the text failed (read-only or not focused?)", 2)
    out(a, describe(n, p), line(describe(n, p)))


def cmd_read(a):
    app = find_app(a.app)
    n, p = pick(app, a)
    d = describe(n, p)
    out(a, d, line(d) + (f"\n{d['text']}" if d.get("text") and len(d["text"]) > 80 else ""))


def cmd_focus(a):
    app = find_app(a.app)
    n, p = pick(app, a)
    if "Component" not in iface(n) or not safe(lambda: Atspi.Component.grab_focus(n), False):
        die("could not focus the element", 2)
    out(a, describe(n, p), "focused: " + line(describe(n, p)))


def cmd_wait(a):
    deadline = time.monotonic() + a.timeout
    cond_text, cond_state = a.until_text, a.state
    while True:
        app = None
        try:
            app = find_app_quiet(a.app)
        except LookupError:
            pass
        found = select(app, a, need=False) if app is not None else []
        if a.gone:
            if not found:
                print("gone")
                return
        else:
            for n, p in found:
                if cond_text is not None and cond_text not in ((text_of(n) or "") + " " + (safe(n.get_name, "") or "")):
                    continue
                if cond_state and cond_state not in states(n):
                    continue
                d = describe(n, p)
                out(a, d, line(d))
                return
        if time.monotonic() >= deadline:
            print(f"timeout after {a.timeout} s", file=sys.stderr)
            sys.exit(1)
        time.sleep(0.2)


def find_app_quiet(spec):
    for x in apps():
        if app_matches(x, spec):
            return x
    raise LookupError


def cmd_status(a):
    from gi.repository import Gio

    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    except GLib.Error as e:
        die(f"no D-Bus session bus: {e.message}")

    def prop(name, value=None):
        if value is None:
            r = bus.call_sync("org.a11y.Bus", "/org/a11y/bus", "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", ("org.a11y.Status", name)), None, Gio.DBusCallFlags.NONE, -1, None)
            return r.unpack()[0]
        bus.call_sync("org.a11y.Bus", "/org/a11y/bus", "org.freedesktop.DBus.Properties", "Set", GLib.Variant("(ssv)", ("org.a11y.Status", name, GLib.Variant("b", value))), None, Gio.DBusCallFlags.NONE, -1, None)

    try:
        if a.enable or a.disable:
            prop("IsEnabled", bool(a.enable))
        st = {"IsEnabled": prop("IsEnabled"), "ScreenReaderEnabled": prop("ScreenReaderEnabled")}
    except GLib.Error as e:
        die(f"AT-SPI bus not available ({e.message}); is at-spi2-core installed and the session running?")
    out(a, st, f"IsEnabled={st['IsEnabled']} ScreenReaderEnabled={st['ScreenReaderEnabled']}"
        + ("" if a.enable or a.disable else "\n(IsEnabled=true makes Qt and Chromium/Electron apps started afterwards expose accessibility)"))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0], formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__.split("\n", 2)[2])
    sub = ap.add_subparsers(dest="cmd", required=True)

    def sel(p):
        p.add_argument("app")
        p.add_argument("--role")
        p.add_argument("--name")
        p.add_argument("--name-contains")
        p.add_argument("--text")
        p.add_argument("--path")
        p.add_argument("--showing", action="store_true")
        p.add_argument("--inside")
        p.add_argument("--index", type=int, default=0)
        p.add_argument("--json", action="store_true")
        return p

    p = sub.add_parser("apps")
    p.add_argument("--json", action="store_true")
    p = sub.add_parser("tree")
    p.add_argument("app")
    p.add_argument("--depth", type=int, default=40)
    p.add_argument("--all", action="store_true", help="include unnamed containers")
    p.add_argument("--json", action="store_true")
    p = sel(sub.add_parser("find"))
    p.add_argument("--limit", type=int, default=50)
    p = sel(sub.add_parser("do"))
    p.add_argument("--action")
    p = sel(sub.add_parser("set-text"))
    p.add_argument("--value", required=True)
    sel(sub.add_parser("read"))
    sel(sub.add_parser("focus"))
    p = sel(sub.add_parser("wait"))
    p.add_argument("--until-text", help="wait until the element's text or name contains this")
    p.add_argument("--state", choices=sorted(STATES))
    p.add_argument("--gone", action="store_true", help="wait until no element matches")
    p.add_argument("--timeout", type=float, default=10)
    p = sub.add_parser("status")
    g = p.add_mutually_exclusive_group()
    g.add_argument("--enable", action="store_true")
    g.add_argument("--disable", action="store_true")
    p.add_argument("--json", action="store_true")
    a = ap.parse_args()
    {"status": cmd_status, "apps": cmd_apps, "tree": cmd_tree, "find": cmd_find, "do": cmd_do, "set-text": cmd_set_text, "read": cmd_read, "focus": cmd_focus, "wait": cmd_wait}[a.cmd](a)


if __name__ == "__main__":
    main()
