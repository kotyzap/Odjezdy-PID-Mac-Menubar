ODJEZDY PID FOR UBUNTU
Neoficiální aplikace od 4xs.dev

Live PID departures from your stop, in the Ubuntu top bar. Free, from www.4xs.dev

Made for Ubuntu 24.04 and 26.04 with the standard desktop.


INSTALL (once)

1. Save Odjezdy-PID-Ubuntu.deb in Downloads.
2. Open Terminal and paste this line:

   sudo apt install ~/Downloads/Odjezdy-PID-Ubuntu.deb

   On some versions of Ubuntu a double-click on the file works too.
3. Open "Odjezdy PID" from the applications.


SET UP

1. For the first 5 minutes the app shows live departures without a key,
   starting with a station near you.
2. Search for your stop (accents don't matter) and click the direction.
   Or type a line number, such as 22, to see its stops. "22 malo" narrows
   them down.
3. Click a line's number to hide it.
4. Get your own free Golemio key. The app shows how, step by step. The key
   stays in your computer's keyring.
5. Switch on "Open at login".

You can close the window. The departures stay in the top bar. Click them for
more departures, Settings and Quit. You can watch two stops.

The line numbers in the menu get their colors when you next log in.

To update, install the new file the same way and open the app again.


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
Letters in the line numbers: Barlow, SIL Open Font License 1.1,
https://github.com/jpt/barlow
This is not an official PID app.


REMOVE

   sudo apt remove odjezdy-pid

Your settings stay in ~/.config/odjezdy-pid, and the key stays in "Passwords
and Keys" as "Odjezdy PID: Golemio API key". Delete them there.
