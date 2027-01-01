# Odjezdy PID – Mac Menubar

Neoficiální aplikace od [4xs.dev](https://www.4xs.dev)

The next departures from your Prague public transport stop, live in the Mac menu bar:

`🚋 22 - 5 min    🚋 23 - 9 min    🚋 22 - 14 min`

**[Download and setup: odjezdypid.4xs.dev](https://odjezdypid.4xs.dev)**

![Three live tram departures in the Mac menu bar, with the website open below](Website/public/img/screenshot-en.png)

- Shows up to three departures. Click them for a panel with more departures, delays and the settings.
- Follows one stop or two, each with its own direction and lines.
- Works for buses, trams, metro, trains, trolleybuses, ferries and the funicular.
- Hides departures you can't catch any more. You set the limit.
- Shows the minutes left, the time, or both in turn.
- Works for 5 minutes without a key, so you can try it first.
- Needs macOS 13 or newer, and after the trial your own free [Golemio API key](https://api.golemio.cz/api-keys/), which stays in your Mac's Keychain.

The app isn't registered with Apple, so the first launch needs System Settings > Privacy & Security > Open Anyway. It hasn't been tested on an Intel Mac yet.

## Get a free Golemio key

1. [Sign up at Golemio](https://api.golemio.cz/api-keys/auth/sign-up) with your email and a password.
2. Open the email from Golemio and confirm your registration.
3. [Sign in](https://api.golemio.cz/api-keys/), create a new API key and copy all of it.
4. In Odjezdy PID, click "Get a free key", paste it into the "API key" field and click "Save key".

## Build

You need Apple's Command Line Tools (`xcode-select --install`).

```sh
cd "Odjezdy PID"
./build.sh        # makes Odjezdy-PID-<version>.zip in the folder above
./build.sh test   # runs the tests
```

## Website

The page is in `Website/public` and runs on Cloudflare Workers. To deploy it, run `npx wrangler deploy` in `Website`.

The demo starts with a bigger station near the visitor. `Website/src/worker.js` picks it from Cloudflare's approximate position of their network, which it doesn't store, and falls back to Smíchovské nádraží. "Try your location now" finds the nearest stop in the browser and sends only the stop number. Live departures need a Golemio key as the Worker secret `GOLEMIO_KEY`; without it the page shows made-up times. The app's 5-minute trial uses the same Worker, with a daily limit for each network. `python3 stops.py` updates the stop lists.

## Credits

- Stop list: [PID](https://pid.cz/en/opendata/) (Prague Integrated Transport), CC BY 4.0
- Live departures: [Golemio](https://golemio.cz)
- Website font: [Barlow](https://github.com/jpt/barlow), SIL Open Font License 1.1

This is not an official PID app.
