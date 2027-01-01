#!/usr/bin/python3
"""Odjezdy PID for Ubuntu - top bar item, its menu and the window. 4xs.dev"""
import os
import sys
import threading
import time

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Secret", "1")
gi.require_version("AyatanaAppIndicator3", "0.1")
from gi.repository import AyatanaAppIndicator3 as Indicator, Gio, GLib, Gtk, Secret

import core
from core import FetchError, icon

CONFIG = f"{GLib.get_user_config_dir()}/odjezdy-pid/settings.json"
FONT = "/usr/share/fonts/truetype/odjezdy-pid/odjezdy-pid-badges.ttf"
STOPS = f"{GLib.get_user_cache_dir()}/odjezdy-pid/stops.json"
AUTOSTART = f"{GLib.get_user_config_dir()}/autostart/odjezdy-pid.desktop"
SCHEMA = Secret.Schema.new("dev.4xs.odjezdy-pid", Secret.SchemaFlags.NONE, {})
ROWS = 6   # departures of each stop in the menu


def background(work, done):
    """Runs work in a thread, then done(result, error) in the main loop."""
    def run():
        try:
            result = (work(), None)
        except Exception as e:
            result = (None, e)
        GLib.idle_add(lambda: done(*result) and False)
    threading.Thread(target=run, daemon=True).start()


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "wb") as f:
        f.write(data)
    os.replace(path + ".new", path)


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read()
    except OSError:
        return b""


def start_time(pid):
    """When a process started, in seconds since 1970."""
    ticks = int(read(f"/proc/{pid}/stat").rsplit(b")", 1)[1].split()[19])
    booted = next(int(l.split()[1]) for l in read("/proc/stat").splitlines() if l.startswith(b"btime"))
    return booted + ticks / os.sysconf("SC_CLK_TCK")


class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="dev._4xs.OdjezdyPid", flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
        self.window = None
        self.indicator = None
        self.key = None
        self.key_error = False    # the keyring didn't let the app read the key
        self.key_page = False
        self.live = {}            # by direction: departures, error, success (time)
        self.groups = []
        self.stops_error = None
        self.loading_stops = False
        self.start = None
        self.tab = 0              # the stop that the settings show; len(watches) while one is being added
        self.show_time = False
        self.tried = 0
        self.trial_timer = self.switching = None
        self.badges = None        # can the top bar draw the colored badges? None: not known yet
        self.look = Gio.Settings.new("org.gnome.desktop.interface")

    # Settings

    @property
    def watches(self):
        return self.settings["watches"]

    def save(self):
        write(CONFIG, core.json.dumps(self.settings, ensure_ascii=False).encode())
        self.update()

    @property
    def watch(self):
        return self.watches[self.tab] if self.tab < len(self.watches) else None

    @property
    def on_trial(self):
        return not self.key and not self.key_error and core.trial_left(self.settings["trialStart"]) > 0

    # Start

    def do_startup(self):
        Gtk.Application.do_startup(self)
        self.settings = core.load_settings(read(CONFIG))
        self.make_menu()
        self.hold()   # keeps running without a window
        Secret.password_lookup(SCHEMA, {}, None, self.key_loaded)
        GLib.timeout_add_seconds(10, self.tick)

    def do_command_line(self, line):
        if "--background" not in line.get_arguments():
            self.open()
        return 0

    def do_activate(self):
        self.open()

    def key_loaded(self, _, result):
        try:
            self.key = Secret.password_lookup_finish(result)
            self.key_error = False
        except GLib.Error:
            self.key_error = True
        self.key_page = not self.key and not self.key_error and not self.on_trial
        self.ready = True
        self.refresh()
        self.load_stops()
        self.update()
    ready = False

    def reload_key(self):
        Secret.password_lookup(SCHEMA, {}, None, self.key_loaded)

    def tick(self):
        # The minutes count down between the downloads. The wall clock also notices a computer that slept.
        if self.ready and abs(time.time() - self.tried) >= 59:
            self.refresh()
        self.update_bar()
        if self.window:
            self.window.show_boards()
        return True

    # Departures

    def refresh(self):
        self.tried = time.time()
        for w in self.watches:
            self.refresh_one(w["choice"])

    def refresh_one(self, c):
        if not self.key and not self.on_trial:
            return
        key = self.key
        background(lambda: core.fetch_departures(c["gtfsIds"], key), lambda found, error: self.refreshed(c["id"], key, found, error))

    def refreshed(self, direction, key, found, error):
        if key != self.key:
            return   # the key changed meanwhile
        if error:
            old = self.live.get(direction, {"departures": [], "success": 0})
            self.live[direction] = {**old, "error": error if isinstance(error, FetchError) else FetchError("offline")}
            if not key and not self.settings["trialStart"]:
                self.key_page = True   # no trial to show, so explain the key
        else:
            self.live[direction] = {"departures": found, "error": None, "success": time.time()}
            if not key and not self.settings["trialStart"]:
                self.settings["trialStart"] = time.time()
                self.save()
        self.update()

    def trial_ended(self):
        self.trial_timer = None
        if not self.key and not self.key_error:
            self.live = {}
            self.key_page = True
            self.update()
            self.open()
        return False

    def try_key(self, text, done):
        key = text.strip()

        def saved(_, result):
            try:
                ok = Secret.password_store_finish(result)
            except GLib.Error:
                ok = False
            if not ok:
                return done("The keyring refused to save the key")
            self.key, self.key_error, self.key_page = key, False, False
            self.refresh()
            self.update()
            done(None)

        def checked(_, error):
            if error:
                done(error.text if isinstance(error, FetchError) else str(error))
            else:
                Secret.password_store(SCHEMA, {}, Secret.COLLECTION_DEFAULT, "Odjezdy PID: Golemio API key", key, None, saved)
        background(lambda: core.check_key(key), checked)

    # Stops

    def load_stops(self):
        """The list changes daily, so a copy older than a day is downloaded again."""
        if self.loading_stops or (self.groups and time.time() - self.stops_time < 86400):
            return
        self.loading_stops, self.stops_error = True, None

        def work():
            data = read(STOPS)
            if data and time.time() - os.path.getmtime(STOPS) < 86400:
                return core.parse_stops(data), os.path.getmtime(STOPS)
            try:
                new = core.get(core.STOPS, timeout=60)
                groups = core.parse_stops(new)
                write(STOPS, new)
                return groups, time.time()
            except Exception:
                if data:
                    return core.parse_stops(data), 0
                raise

        def done(result, error):
            self.loading_stops = False
            if error:
                self.stops_error = "Couldn't download the PID stop list."
            else:
                self.groups, self.stops_time = result
                self.update_choices()
                self.suggest_start()
            self.update()
        background(work, done)

    def suggest_start(self):
        """Starts with a station near the person, so that the first thing they see is live departures."""
        if self.watches or self.start:
            return

        def done(start, _):
            group = core.start_stop(start, self.groups)
            if group and not self.watches:
                self.start = start
                self.pick(group, core.directions(group)[0])
        background(core.fetch_start, done)

    def pick(self, group, direction, only=None):
        """With `only`, the platform's other lines start hidden."""
        # Choosing the same direction again keeps its hidden lines.
        hidden = self.watch["choice"]["hidden"] if self.watch and self.watch["choice"]["id"] == direction["id"] else []
        if only:
            hidden = [l for l in direction["lines"] if l != only]
        choice = core.make_choice(group, direction, hidden)
        if self.watch:
            self.watch["choice"] = choice
        elif not self.watches:
            self.watches.append({"choice": choice, "walk": 3, "count": 3})
        else:
            # Two from the first stop and one from the second still fit in most top bars.
            self.watches[0]["count"] = min(self.watches[0]["count"], 2)
            self.watches.append({"choice": choice, "walk": self.watches[0]["walk"], "count": 1})
        self.update_choices()
        self.refresh_one(self.watch["choice"])

    def update_choices(self):
        """Keeps each stop's lines and ids current, and its heading to where the lines that are switched on go."""
        for w in self.watches:
            group = next((g for g in self.groups if any(s["id"] == w["choice"]["id"] for s in g["stops"])), None)
            if group:
                w["choice"] = core.updated(group, w["choice"])
        self.save()

    def toggle_line(self, line):
        hidden = self.watch["choice"]["hidden"]
        hidden.remove(line) if line in hidden else hidden.append(line)
        self.update_choices()

    def remove_stop(self):
        del self.watches[self.tab]
        self.tab = 0
        self.save()

    # Top bar

    def make_menu(self):
        self.indicator = Indicator.Indicator.new("odjezdy-pid", "odjezdy-pid-symbolic", Indicator.IndicatorCategory.APPLICATION_STATUS)
        self.indicator.set_title("Odjezdy PID")
        menu = Gtk.Menu()

        def item(text, action, sensitive=True):
            i = Gtk.MenuItem(label=text, sensitive=sensitive)
            i.connect("activate", lambda _: action())
            i.show()
            menu.append(i)
            return i
        self.note = item("", self.open)
        self.boards = []
        for _ in range(core.MAX_STOPS):
            head = item("", self.open, False)
            rows = [item("", self.open) for _ in range(ROWS)]
            line = Gtk.SeparatorMenuItem()
            menu.append(line)
            self.boards.append((head, rows, line))
        item("Refresh", self.refresh)
        item("Settings…", self.open)
        item("Quit", self.quit)
        self.menu = menu
        self.update_bar()
        self.indicator.set_menu(menu)
        self.indicator.set_status(Indicator.IndicatorStatus.ACTIVE)

    def check_badges(self):
        """A top bar that started before the font was installed shows boxes instead of badges, until the next login."""
        try:
            bus = self.get_dbus_connection()
            pid = bus.call_sync("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "GetConnectionUnixProcessID",
                                GLib.Variant("(s)", ("org.kde.StatusNotifierWatcher",)), None, Gio.DBusCallFlags.NONE, 1000, None).unpack()[0]
            self.badges = os.stat(FONT).st_ctime < start_time(pid)
        except (GLib.Error, OSError, LookupError, ValueError, AttributeError, StopIteration):
            pass   # no top bar yet, so ask again later

    def line_name(self, d):
        return core.badge(d["line"], d["type"], self.look.get_string("color-scheme") == "prefer-dark") if self.badges else d["line"]

    def missing(self):
        """What the person has to do before departures can show."""
        if not self.ready:
            return "…", ""
        if self.key_error:
            return "key locked", "Your saved key is locked"
        if not self.key and (not self.on_trial or (not self.settings["trialStart"] and any(l["error"] for l in self.live.values()))):
            return "add key", "Get your free Golemio key"
        if not self.watches:
            return "choose stop", "Choose your stop"

    def update_bar(self):
        now, missing = time.time(), self.missing()
        if self.badges is None:
            self.check_badges()
        two = len(self.watches) > 1
        parts = []
        for w in self.watches:
            name = core.short_name(w["choice"]["stop"]) + " " if two and self.settings["showNames"] else ""
            parts.append(name + self.bar_part(w, now))
        text = f"🚌 {missing[0]}" if missing else "  │  ".join(parts)
        if text != self.indicator.get_label():
            self.indicator.set_label(text, "")

        def show(item, text):
            item.set_visible(bool(text))
            if text and item.get_label() != text:
                item.set_label(text)
        show(self.note, missing[1] if missing else "")
        for i, (head, rows, line) in enumerate(self.boards):
            w = self.watches[i] if i < len(self.watches) and not missing else None
            line.set_visible(bool(w) or (i == 0 and bool(missing)))
            texts = [""] * ROWS
            if w:
                c, live = w["choice"], self.live.get(w["choice"]["id"])
                found = [f"{core.minutes(d, now):\u2007>3} min   {core.clock(d)}   {icon(d['type'])} {self.line_name(d)}  {core.clean(d['to'])}   {core.status(d)}"
                         for d in core.upcoming(live["departures"] if live else [], c, now)]
                if live and live["error"]:
                    found.insert(0, f"⚠️ {live['error'].text}")
                elif not found:
                    found = ["Nothing in the next 6 hours" if live else "Loading departures…"]
                texts = (found + texts)[:ROWS]
            show(head, f"{w['choice']['stop']} → {w['choice']['destinations']}" if w else "")
            for row, text in zip(rows, texts):
                show(row, text)

    def bar_part(self, w, now):
        symbol, live = icon(w["choice"]["type"]), self.live.get(w["choice"]["id"])
        # Short outages keep the last known times; after 10 minutes they can't be trusted.
        if not live or now - live["success"] > 600:
            return f"{symbol} " + ("?" if live and live["error"] else "…")
        texts = core.bar_texts(core.upcoming(live["departures"], w["choice"], now), w, now)
        return "    ".join(self.same_width(*t) for t in texts) or f"{symbol} –"

    def same_width(self, as_minutes, as_time):
        """In the mode that switches, widens the shorter text with thin spaces, so that nothing moves."""
        text = as_time if self.show_time else as_minutes
        if self.settings["display"] != "both":
            return text
        layout = self.note.create_pango_layout("")

        def width(s):
            layout.set_text(s, -1)
            return layout.get_size()[0]
        gap = max(width(as_minutes), width(as_time)) - width(text)
        return text + "\u200a" * round(gap / max(1, width("\u200a" * 10) / 10))

    def update(self):
        """Shows the current state everywhere."""
        mode = self.settings["display"]
        if mode != "both":
            if self.switching:
                GLib.source_remove(self.switching)
                self.switching = None
            self.show_time = mode == "time"
        elif not self.switching:
            def switch():
                self.show_time = not self.show_time
                self.update_bar()
                return True
            self.switching = GLib.timeout_add_seconds(5, switch)
        if not self.key and self.settings["trialStart"] and self.on_trial and not self.trial_timer:
            self.trial_timer = GLib.timeout_add(int(core.trial_left(self.settings["trialStart"]) * 1000) + 100, self.trial_ended)
        self.update_bar()
        if self.window:
            self.window.render()

    def open(self):
        from window import Window
        if self.window:
            # Wayland lets a new window come to the front, but not one that is already open behind others.
            self.window.destroy()
        self.tab = 0
        self.window = Window(self)
        self.window.connect("destroy", self.closed)
        self.window.present()
        self.load_stops()

    def closed(self, window):
        if self.window is window:
            self.window = None

    # Open at login

    @property
    def at_login(self):
        return os.path.exists(AUTOSTART)

    def set_login(self, on):
        if on and not self.at_login:
            write(AUTOSTART, b"[Desktop Entry]\nType=Application\nName=Odjezdy PID\nExec=odjezdy-pid --background\nTryExec=odjezdy-pid\nIcon=odjezdy-pid\n")
        elif not on and self.at_login:
            os.remove(AUTOSTART)


if __name__ == "__main__":
    GLib.set_prgname("odjezdy-pid")   # ties the window to odjezdy-pid.desktop
    GLib.set_application_name("Odjezdy PID")
    sys.exit(App().run(sys.argv))
