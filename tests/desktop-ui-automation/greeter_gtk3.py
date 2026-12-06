import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk
w = Gtk.Window(title="Greeter GTK3"); box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
e = Gtk.Entry(); e.set_placeholder_text("Name"); l = Gtk.Label(label="waiting"); b = Gtk.Button(label="Greet")
b.connect("clicked", lambda *_: l.set_text(f"Hello {e.get_text()}")); e.connect("activate", lambda *_: b.clicked())
for x in (e, b, l): box.pack_start(x, False, False, 0)
w.add(box); w.connect("destroy", Gtk.main_quit); w.show_all(); Gtk.main()
