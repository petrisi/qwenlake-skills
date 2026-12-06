import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk
w = Gtk.Window(title="Greeter GTK3")
# Client-side decorations (header bar), as in most GNOME apps: titlebar buttons appear in the tree.
hb = Gtk.HeaderBar(title="Greeter GTK3"); hb.set_show_close_button(True); w.set_titlebar(hb); box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
e = Gtk.Entry(); e.set_placeholder_text("Name"); l = Gtk.Label(label="waiting"); b = Gtk.Button(label="Greet")
b.connect("clicked", lambda *_: l.set_text(f"Hello {e.get_text()}")); e.connect("activate", lambda *_: b.clicked())
def show_dialog(*_):
    d = Gtk.Dialog(title="Error", transient_for=w, modal=True)
    d.get_content_area().add(Gtk.Label(label="Something went wrong"))
    d.add_button("Close", Gtk.ResponseType.CLOSE)
    d.connect("response", lambda dd, r: dd.destroy())
    d.show_all()
o = Gtk.Button(label="Open dialog"); o.connect("clicked", show_dialog)
for x in (e, b, l, o): box.pack_start(x, False, False, 0)
w.add(box); w.connect("destroy", Gtk.main_quit); w.show_all(); Gtk.main()
