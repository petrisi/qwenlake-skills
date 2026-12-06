import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gtk
def act(app):
    w = Gtk.ApplicationWindow(application=app, title="Greeter GTK4"); box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    e = Gtk.Entry(); e.set_placeholder_text("Name"); l = Gtk.Label(label="waiting"); b = Gtk.Button(label="Greet")
    b.connect("clicked", lambda *_: l.set_text(f"Hello {e.get_text()}")); e.connect("activate", lambda *_: b.emit("clicked"))
    for x in (e, b, l): box.append(x)
    w.set_child(box); w.present()
a = Gtk.Application(application_id="test.greeter.gtk4"); a.connect("activate", act); a.run()
