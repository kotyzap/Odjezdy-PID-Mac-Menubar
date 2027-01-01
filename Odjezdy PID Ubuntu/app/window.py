"""Odjezdy PID for Ubuntu - the window, styled like the panel of the Mac app and odjezdypid.4xs.dev. 4xs.dev"""
import math
import os
import time

from gi.repository import Gdk, Gio, GLib, Gtk, Pango

import core
from core import icon

HERE = os.path.dirname(os.path.realpath(__file__))
with open(f"{HERE}/VERSION") as f:
    VERSION = f.read().strip()
# name: (light, dark). The line colors are those that PID uses, lighter in dark mode where they would disappear.
COLORS = {
    "metroA": ("#00985f", "#15b377"), "metroB": ("#f5b21a", "#ffc53a"), "metroC": ("#d5213d", "#f04058"),
    "sky": ("#dcebf8", "#0c2138"), "paper": ("#ffffff", "#081523"), "ink": ("#10263c", "#eaf2fa"), "soft": ("#47607a", "#a3b8cc"),
    "accent": ("#0d5499", "#2b7fe0"), "link": ("#0d5499", "#7db4f5"), "field": ("#7d93a8", "#5c7690"),
    "bus": ("#007da8", "#1c93bf"), "tram": ("#7a0603", "#c8423e"), "train": ("#251e62", "#6f67c4"), "trolleybus": ("#80166f", "#b84aa6"),
    "ferry": ("#00b3cb", "#00b3cb"), "funicular": ("#c9d022", "#c9d022"),
}


def color_name(line, kind):
    if kind == "metro":
        return {"A": "metroA", "B": "metroB"}.get(line, "metroC")
    return kind if kind in COLORS else "bus"


def box(*children, vertical=False, spacing=8, css=""):
    b = Gtk.Box(orientation=Gtk.Orientation.VERTICAL if vertical else Gtk.Orientation.HORIZONTAL, spacing=spacing)
    for c in children:
        b.add(c)
    return style(b, css)


def style(widget, css):
    for c in css.split():
        widget.get_style_context().add_class(c)
    return widget


def text(s, css="", wrap=False, markup=False, grow=False, end=False):
    l = Gtk.Label(xalign=1 if end else 0, hexpand=grow, wrap=wrap)
    l.set_markup(s) if markup else l.set_text(s)
    if wrap:
        l.set_max_width_chars(40)
    else:
        l.set_ellipsize(Pango.EllipsizeMode.END if grow else Pango.EllipsizeMode.NONE)
    return style(l, css)


def button(child, action, css="", name=None):
    b = Gtk.Button(relief=Gtk.ReliefStyle.NONE) if "plain" in css else Gtk.Button()
    if isinstance(child, str):
        child = text(child)
        child.set_xalign(0.5)
    b.add(child)
    b.connect("clicked", lambda _: action())
    b.set_valign(Gtk.Align.CENTER)
    if name:
        b.get_accessible().set_name(name)
    return style(b, css)


def badge(line, kind, on=True):
    l = text(line, f"badge line-{color_name(line, kind)}" if on else "badge off")
    l.set_xalign(0.5)
    l.set_valign(Gtk.Align.CENTER)
    return l


def flow(children):
    f = Gtk.FlowBox(selection_mode=Gtk.SelectionMode.NONE, column_spacing=5, row_spacing=5, max_children_per_line=9, min_children_per_line=5, halign=Gtk.Align.START)
    for c in children:
        item = Gtk.FlowBoxChild(can_focus=False)
        item.add(c)
        f.add(item)
    return f


class Window(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="Odjezdy PID", icon_name="odjezdy-pid", resizable=False)
        self.app = app
        self.group = None       # the stop whose directions are shown
        self.key_note = ""
        self.look = Gio.Settings.new("org.gnome.desktop.interface")
        self.css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), self.css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        handler = self.look.connect("changed::color-scheme", lambda *_: (self.set_colors(), self.render()))
        self.set_colors()

        self.top, self.found, self.options = (Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16) for _ in range(3))
        self.boards = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        self.found.set_spacing(0)
        self.search_title = text("", "sign h2")
        self.entry = Gtk.SearchEntry(placeholder_text="Stop name or line number, such as Anděl or 22")
        self.entry.connect("search-changed", self.searched)
        self.search_box = box(self.search_title, self.entry, self.found, vertical=True, spacing=10)
        self.key_box = self.make_key_page()
        content = box(self.top, self.search_box, self.options, self.key_box, vertical=True, spacing=16, css="content")
        self.scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, propagate_natural_height=True)
        self.scroll.add(content)
        area = Gdk.Display.get_default().get_monitor(0).get_workarea()
        self.scroll.set_max_content_height(min(700, max(300, area.height - 220)))
        header = Gtk.DrawingArea()
        header.connect("draw", self.draw_map)
        title = text("Odjezdy PID", "sign h1")
        title.set_valign(Gtk.Align.END)
        over = Gtk.Overlay()
        over.add(header)
        over.add_overlay(title)
        self.add(box(over, self.scroll, vertical=True, spacing=0))
        header.set_size_request(480, 78)
        self.connect("key-press-event", lambda _, e: e.keyval == Gdk.KEY_Escape and not self.entry.get_text() and (self.close() or True))
        clock = GLib.timeout_add_seconds(1, self.show_trial)

        def destroyed(_):
            GLib.source_remove(clock)
            self.look.disconnect(handler)
            Gtk.StyleContext.remove_provider_for_screen(Gdk.Screen.get_default(), self.css)
        self.connect("destroy", destroyed)
        self.show_all()
        self.render()

    def set_colors(self):
        self.dark = self.look.get_string("color-scheme") == "prefer-dark"
        Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", self.dark)
        css = "".join(f"@define-color {n} {c[self.dark]};\n.line-{n} {{ background: {c[self.dark]}; }}\n" for n, c in COLORS.items())
        with open(f"{HERE}/style.css") as f:
            self.css.load_from_data((css + f.read()).encode())

    def color(self, name):
        c = Gdk.RGBA()
        c.parse(COLORS[name][self.dark])
        return c

    # Drawings

    def draw_map(self, area, cr):
        """Three metro lines crossing the top, as in the Mac app."""
        w = area.get_allocated_width()
        Gdk.cairo_set_source_rgba(cr, self.color("sky"))
        cr.paint()
        cr.set_line_width(9)
        cr.set_line_cap(1)
        cr.set_line_join(1)
        cr.translate(0, -12)
        for name, points in (("metroA", [(178, 122), (120, 64), (96, 64), (-10, -42)]), ("metroB", [(168, 90), (122, 90), (72, 40), (-10, 40)]),
                             ("metroC", [(-10, 92), (50, 92), (158, -16)])):
            Gdk.cairo_set_source_rgba(cr, self.color(name))
            for x, y in points:
                cr.line_to(w - x, y)
            cr.stroke()
        for x, y, r in ((133, 77, 2.5), (24, 40, 2.5), (128, 14, 2.5), (96, 64, 7.5), (72, 40, 7.5)):
            cr.arc(w - x, y, r, 0, 2 * math.pi)
            cr.set_source_rgb(1, 1, 1)
            cr.fill_preserve()
            cr.set_line_width(2.5)
            cr.set_source_rgba(0.06, 0.15, 0.24, r > 3)
            cr.stroke()

    def rail(self, name, up=True, down=True, filled=False, stop=True):
        """One stop on a vertical line. Rows without spacing between them join into one line."""
        area = Gtk.DrawingArea(width_request=18)

        def draw(a, cr):
            h = a.get_allocated_height()
            Gdk.cairo_set_source_rgba(cr, self.color(name))
            top = 0 if up else 12
            cr.rectangle(5.5, top, 7, max(0, (h if down else 12) - top))
            cr.fill()
            if stop:
                cr.arc(9, 12, 6.2, 0, 2 * math.pi)
                Gdk.cairo_set_source_rgba(cr, self.color(name if filled else "paper"))
                cr.fill_preserve()
                Gdk.cairo_set_source_rgba(cr, self.color(name))
                cr.set_line_width(3.5)
                cr.stroke()
        area.connect("draw", draw)
        return area

    # Contents

    def fill(self, parent, children):
        for c in parent.get_children():
            if c is not self.boards:
                c.destroy()
            else:
                parent.remove(c)
        for c in children:
            parent.add(c)
            c.show_all()

    def render(self):
        app, key_page = self.app, self.app.key_page
        searching = bool(self.entry.get_text()) and not key_page
        self.key_box.set_visible(key_page)
        self.top.set_visible(not key_page)
        self.search_box.set_visible(not key_page)
        self.options.set_visible(not key_page and not searching)
        # Search results change with each letter, so the window keeps some height while they show.
        self.found.set_size_request(-1, 330 if searching else -1)
        if key_page:
            self.show_key_page()
            return
        self.trial = None
        parts = []
        if app.ready and app.key_error:
            parts.append(self.banner("Your saved key is locked", "The keyring didn't let the app read it.",
                                     button("Try again", app.reload_key), button("Use another key", self.open_key_page)))
        elif app.ready and not app.key:
            parts.append(self.banner("", "", button("Get a free key", self.open_key_page, "main")))
        if app.watches:
            if not searching:
                self.show_boards()
                parts += [self.boards, Gtk.Separator()]
            parts.append(self.tabs())
            if not searching and app.watch:
                parts.append(self.current(app.watch["choice"]))
        self.fill(self.top, parts)
        self.show_trial()
        if not app.watch:
            self.search_title.set_text("Choose the second stop" if app.watches else "Choose your stop")
        else:
            self.search_title.set_text("Choose your stop" if app.start and app.tab == 0 else "Choose another stop")
        self.show_found()
        self.fill(self.options, self.make_options())

    def banner(self, title, detail, *buttons):
        head, small = text(title, "sign h3"), text(detail, "small")
        if not title:
            self.trial = head, small
        words = box(head, small, vertical=True, spacing=2)
        words.set_hexpand(True)
        return box(words, *buttons, css="banner")

    def show_trial(self):
        if self.app.key_page or not getattr(self, "trial", None):
            return True
        left = math.ceil(core.trial_left(self.app.settings["trialStart"]))
        self.trial[0].set_text(f"Live trial: {left // 60}:{left % 60:02} left" if left else "Your trial has ended")
        self.trial[1].set_text("Then the app needs your own free key." if left else "A free key brings your departures back.")
        return True

    def show_boards(self):
        """Redrawn every 10 seconds, on its own, so that nothing else in the window is disturbed."""
        app, now, parts = self.app, time.time(), []
        for w in app.watches:
            c = w["choice"]
            live = app.live.get(c["id"])
            rows = [box(text(c["stop"], "sign h2"), text(f"→ {c['destinations']}", "sign soft", grow=True))]
            if live and live["error"]:
                rows.append(text(f"⚠️ {live['error'].text}", "bad"))
            found = core.upcoming(live["departures"] if live else [], c, now)[:3 if len(app.watches) > 1 else 5]
            for d in found:
                state = "soft" if d["late"] is None else "bad" if d["late"] > 0 else "good"
                left = text(f"{core.minutes(d, now)} min", "sign h3", end=True)
                left.set_size_request(62, -1)
                rows.append(box(text(icon(d["type"]), "emoji"), badge(d["line"], d["type"]), text(core.clean(d["to"]), grow=True),
                                text(core.status(d), f"small {state}"), text(core.clock(d), "soft"), left))
            if not found and not (live and live["error"]) and (app.key or app.on_trial):
                rows.append(text("Nothing in the next 6 hours" if live else "Loading departures…", "soft"))
            parts.append(box(*rows, vertical=True, spacing=6))
        self.fill(self.boards, parts)

    def tabs(self):
        app, found = self.app, []

        def choose(i):
            app.tab = i
            self.clear()
            if not app.watch:
                self.entry.grab_focus()
        names = [f"{i + 1}. {core.short_name(w['choice']['stop'])}" for i, w in enumerate(app.watches)]
        if len(names) < core.MAX_STOPS:
            names.append("+ Add a second stop")
        for i, name in enumerate(names):
            found.append(button(name, lambda i=i: choose(i), "pill on" if i == app.tab else "pill"))
        row = box(*found)
        if len(app.watches) > 1 and app.watch:
            row.pack_end(button("Remove", app.remove_stop), False, False, 0)
        return row

    def current(self, c):
        name = color_name(c["lines"][0] if c["lines"] else "", c["type"])
        to = text(c["destinations"], "sign soft", grow=True)
        parts = [box(box(box(self.rail(name, up=False), text(c["stop"], "sign h2 rail-row"), spacing=10),
                         box(self.rail(name, down=False, filled=True), to, spacing=10), vertical=True, spacing=0),
                     text(icon(c["type"]), "big"))]
        if len(c["lines"]) > 1:
            found = []
            for line in c["lines"]:
                on = line not in c["hidden"]
                b = button(badge(line, c["lineTypes"].get(line, c["type"]), on), lambda line=line: self.app.toggle_line(line), "plain",
                           f"Line {line}, {'shown' if on else 'hidden'}")
                b.set_tooltip_text(f"{'Hide' if on else 'Show'} line {line}")
                found.append(b)
            parts += [flow(found), text("Click a line to hide or show it.", "small soft")]
        return box(*parts, vertical=True, spacing=10)

    # Search

    def clear(self):
        self.group = None
        self.entry.set_text("")
        self.render()

    def searched(self, _):
        if self.group and self.entry.get_text() != self.group["name"]:
            self.group = None
        self.render()

    def choose(self, group, direction, only=None):
        self.app.pick(group, direction, only)
        self.clear()

    def show_found(self):
        app, query = self.app, self.entry.get_text()
        if app.stops_error:
            self.fill(self.found, [box(text(app.stops_error, "bad"), button("Try again", app.load_stops))])
        elif not app.groups:
            self.fill(self.found, [box(Gtk.Spinner(active=True), text("Downloading the stop list…"))])
        elif self.group:
            self.fill(self.found, self.direction_rows(self.group))
        elif query.strip():
            stops, hits = core.search(query, app.groups), core.search_line(query, app.groups)
            rows = []
            for kind in sorted({h["type"] for h in hits}):   # a few numbers, such as P2, are both a train and a ferry
                rows += self.line_rows([h for h in hits if h["type"] == kind])
            if hits and stops:
                rows.append(text("Stops", "sign h3"))
            for g in stops:
                name = box(text(g["name"]), text("".join(map(icon, core.kinds(g)))), text(self.place(g), "small soft", grow=True, end=True), text("›", "soft"))
                rows.append(button(name, lambda g=g: self.open_group(g), "plain row", g["name"]))
            self.fill(self.found, rows or [text(f"No stop or line matches “{query}”.", "soft")])
        else:
            near = core.start_stop(app.start, app.groups) if app.start else None
            if near and app.watch and app.watch["choice"]["stop"] == near["name"]:
                hint = "A station near you, to start with" if app.start["guess"] else "A station to start with"
                self.fill(self.found, [box(text(near["name"], "sign h3"), text(hint, "small soft"))] + self.direction_rows(near))
            else:
                self.fill(self.found, [])

    def open_group(self, group):
        self.group = group
        self.entry.set_text(group["name"])
        self.render()

    def place(self, g):
        return "" if g["municipality"] == "Praha" else g["municipality"]

    def chosen(self, direction):
        return bool(self.app.watch) and self.app.watch["choice"]["id"] == direction["id"]

    def direction_rows(self, group):
        rows = []
        for d in core.directions(group):
            head = box(text(f"→ {d['destinations']}", "strong", grow=True))
            if self.chosen(d):
                head.add(text("✓", "good"))
            if d["platform"]:
                head.add(text(f"Platform {d['platform']}", "small soft"))
            lines = flow([badge(l, d["lineTypes"].get(l, d["type"])) for l in d["lines"]])
            row = box(text(icon(d["type"]), "emoji"), box(head, lines, vertical=True, spacing=6))
            rows += [button(row, lambda d=d: self.choose(group, d), "plain row", f"{group['name']} to {d['destinations']}"), Gtk.Separator()]
        return rows

    def line_rows(self, hits):
        """The line drawn as on a metro map, with the directions you can take from each stop."""
        first = hits[0]
        rows = [box(text(icon(first["type"]), "emoji"), badge(first["line"], first["type"]), text("Stops from A to Z", "small soft"))]
        last = None
        for i, h in enumerate(hits):
            new, on = h["stop"] is not last, self.chosen(h["direction"])
            last = h["stop"]
            to = box(text(f"→ {h['to']}", "link", grow=True))
            if on:
                to.add(text("✓", "good"))
            words = box(to, vertical=True, spacing=2, css="rail-row")
            if new:
                head = box(text(h["stop"]["name"], "strong", grow=True), text(self.place(h["stop"]), "small soft"))
                words.add(head)
                words.reorder_child(head, 0)
            row = box(self.rail(color_name(h["line"], h["type"]), i > 0, i < len(hits) - 1, on, new), words, spacing=10)
            rows.append(button(row, lambda h=h: self.choose(h["stop"], h["direction"], h["line"]), "plain rail", f"{h['stop']['name']} to {h['to']}"))
        return rows

    # Options

    def make_options(self):
        app, s, w = self.app, self.app.settings, self.app.watch
        two = len(app.watches) > 1

        def option(title, detail, *controls):
            words = box(text(title, "strong"), text(detail, "small soft"), vertical=True, spacing=1)
            words.set_hexpand(True)
            return box(words, *controls)

        def change(where, key, value):
            where[key] = value
            app.save()

        def number(key, shown, low, high):
            value = w[key]
            less = button("−", lambda: change(w, key, value - 1), "step", "Less")
            more = button("+", lambda: change(w, key, value + 1), "step", "More")
            less.set_sensitive(value > low)
            more.set_sensitive(value < high)
            return text(shown, "sign h3"), style(box(less, more, spacing=0), "linked")

        def switch(on, action, name):
            b = Gtk.Switch(active=on, valign=Gtk.Align.CENTER)
            b.get_accessible().set_name(name)
            b.connect("notify::active", lambda b, _: action(b.get_active()))
            return b

        modes = style(box(*(button(m.title(), lambda m=m: change(s, "display", m), "mode on" if s["display"] == m else "mode")
                            for m in ("minutes", "time", "both")), spacing=0), "linked")
        rows = [Gtk.Separator(), option("Show departures as", {"minutes": "22 - 8 min", "time": "22 - 15:53, delays included"}.get(s["display"], "Switches every 5 seconds"), modes)]
        if w:
            stop = core.short_name(w["choice"]["stop"])
            rows += [option("Hide departures sooner than", f"At {stop}, so you can still catch them" if two else "So you only see the ones you can catch",
                            *number("walk", f"{w['walk']} min", 0, 30)),
                     option("Departures in the top bar", f"From {stop}" if two else "Show fewer if your top bar is full", *number("count", str(w["count"]), 1, 3))]
        if two:
            rows.append(option("Stop names in the top bar", "Hide them to save space" if s["showNames"] else "The first stop is on the left",
                               switch(s["showNames"], lambda on: change(s, "showNames", on), "Stop names in the top bar")))
        rows.append(option("Open at login", "So your departures are there after a restart", switch(app.at_login, app.set_login, "Open at login")))
        if app.key:
            rows.append(box(text("✓ Golemio key saved", "good", grow=True), button("Change key", self.open_key_page)))
        rows.append(text(f'Version {VERSION}. Made by <a href="https://www.4xs.dev">4xs.dev</a>, not an official PID app.\n'
                         'Stops: <a href="https://pid.cz/en/opendata/">PID</a>, CC BY 4.0. Departures: <a href="https://golemio.cz">Golemio</a>.', "small soft", markup=True))
        return rows

    # Key page

    def open_key_page(self):
        self.app.key_page = True
        self.render()

    def close_key_page(self):
        self.app.key_page = False
        self.key_error.set_text("")
        self.render()

    def make_key_page(self):
        """The steps drawn as stops on a line, as on the website."""
        self.key_title, self.key_intro = text("", "sign h2"), text("", "strong", wrap=True)
        self.key_entry = Gtk.Entry(visibility=False, placeholder_text="API key", hexpand=True, input_purpose=Gtk.InputPurpose.PASSWORD)
        self.key_entry.connect("activate", lambda _: self.save_key())
        self.key_button = button("Save key", self.save_key, "main")
        self.key_error = text("", "bad", wrap=True)
        back = button("‹ Back to departures", self.close_key_page, "plain link")
        back.set_halign(Gtk.Align.START)
        steps = [("Sign up", '<a href="https://api.golemio.cz/api-keys/auth/sign-up">Open Golemio</a> and register with your email and a password.'),
                 ("Confirm your email", "Golemio sends you a message. Click the link in it."),
                 ("Create a key", '<a href="https://api.golemio.cz/api-keys/">Sign in</a>, create a new API key and copy all of it. It\'s long.'),
                 ("Paste it here", "It stays in the keyring on this computer. Don't share it with anyone.")]
        rows = [box(self.rail("metroC", i > 0, i < 3, i == 3),
                    box(text(f"{i + 1}. {title}", "sign h3"), text(detail, wrap=True, markup=True), vertical=True, spacing=3, css="step-row"), spacing=10)
                for i, (title, detail) in enumerate(steps)]
        why = text("Golemio is Prague's data platform. It tells the app when your tram or bus really leaves, and gives everyone a free key.", "soft", wrap=True)
        return box(back, self.key_title, self.key_intro, why, box(*rows, vertical=True, spacing=0), box(self.key_entry, self.key_button), self.key_error,
                   vertical=True, spacing=10)

    def show_key_page(self):
        app = self.app
        self.key_title.set_text("Change your Golemio key" if app.key else "Get your free Golemio key")
        ended = not app.key and not app.key_error and not app.on_trial and app.watches
        self.key_intro.set_visible(bool(ended))
        if ended:
            self.key_intro.set_text(f"Your 5-minute trial has ended. Add a free key to keep {app.watches[0]['choice']['stop']} in your top bar.")

    def save_key(self):
        if not self.key_entry.get_text().strip():
            return
        self.key_button.set_sensitive(False)
        self.key_error.set_text("")

        def done(error):
            if self.app.window is not self:
                return
            self.key_button.set_sensitive(True)
            self.key_error.set_text(error or "")
            if not error:
                self.key_entry.set_text("")
        self.app.try_key(self.key_entry.get_text(), done)

