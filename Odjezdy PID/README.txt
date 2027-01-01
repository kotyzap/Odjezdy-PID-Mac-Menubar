ODJEZDY PID – MAC MENUBAR
Neoficiální aplikace od 4xs.dev

Live PID departures from your stop, in the Mac menu bar. Free, from www.4xs.dev

Needs macOS 13 or newer. Works on Apple silicon and Intel Macs.


INSTALL (once)

1. Drag "Odjezdy PID" into your Applications folder.
2. Open it. macOS says it can't check the app, because it isn't registered
   with Apple. Close that message.
3. Open System Settings > Privacy & Security, scroll down and click
   "Open Anyway" next to Odjezdy PID.


SET UP

1. Open the app. For the first 5 minutes it shows live departures without a
   key, starting with a station near you.
2. Search for your stop (accents don't matter) and click the direction.
   Or type a line number, such as 22, to see its stops. "22 malo" narrows
   them down.
3. Click a line's number to hide it.
4. Get your own free Golemio key. The app shows how, step by step. The key
   stays in your Mac's Keychain.

You can watch two stops, for example when you can walk to either one. Choose
"Add a second stop" in Settings. Each stop has its own lines, time limit and
number of departures. You can hide the stop names in the menu bar to save
space. The first stop is always on the left.

Click the departures in the menu bar to see more of them. Settings open in the
same panel. Escape or a click elsewhere closes it.

If you don't see any departures in the menu bar, it is full: open the app
again and show fewer departures.

After an update, macOS may ask if the app can use its saved key. Choose
"Always Allow". If you clicked "Deny", click the menu bar item and "Try again".


PRIVACY

The app talks to api.golemio.cz (departures) and data.pid.cz (stop list).
Until you choose a stop, it also asks odjezdypid.4xs.dev for a station near
you. That uses the rough position of your internet connection, which isn't
stored.
During the 5-minute trial, departures for your stop come through
odjezdypid.4xs.dev as well. With your own key, they don't.
That server counts trial requests from each network for a day and keeps only
a scrambled form of the network's address.


CREDITS

Stop list: PID (Prague Integrated Transport), CC BY 4.0, https://pid.cz
Live departures: Golemio, https://golemio.cz
This is not an official PID app.


REMOVE

Quit the app and move it to the Trash. To remove its data too, delete
~/Library/Application Support/Odjezdy PID
and the "dev.4xs.prague-departures" item in Keychain Access.
