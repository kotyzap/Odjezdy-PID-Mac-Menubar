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

1. Get a free API key at https://api.golemio.cz/api-keys/ and paste it into
   the app. The key stays in your Mac's Keychain.
2. Search for your stop (accents don't matter) and click the direction.
   Or type a line number, such as 22, to see its stops. "22 malo" narrows
   them down.
3. Click a line's number to hide it.

To change these later, click the departures in the menu bar and choose
Settings. If you don't see them, the menu bar is full: open the app again
and show fewer departures.

After an update, macOS may ask if the app can use its saved key. Choose
"Always Allow".


PRIVACY

The app talks only to api.golemio.cz (departures) and data.pid.cz (stop list).


CREDITS

Stop list: PID (Prague Integrated Transport), CC BY 4.0, https://pid.cz
Live departures: Golemio, https://golemio.cz
This is not an official PID app.


REMOVE

Quit the app and move it to the Trash. To remove its data too, delete
~/Library/Application Support/Odjezdy PID
and the "dev.4xs.prague-departures" item in Keychain Access.
