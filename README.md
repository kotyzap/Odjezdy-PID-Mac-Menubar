# Odjezdy PID – Mac Menubar

Neoficiální aplikace od [4xs.dev](https://www.4xs.dev)

The next departures from your Prague public transport stop, live in the Mac menu bar:

`🚋 22 - 5 min    🚋 23 - 9 min    🚋 22 - 14 min`

**[Download and setup: odjezdypid.4xs.dev](https://odjezdypid.4xs.dev)**

- Shows up to three departures. The open menu lists more, with delays.
- Works for buses, trams, metro, trains, trolleybuses, ferries and the funicular.
- Hides departures you can't catch any more. You set the limit.
- Needs macOS 13 or newer and your own free [Golemio API key](https://api.golemio.cz/api-keys/), which stays in your Mac's Keychain.

The app isn't registered with Apple, so the first launch needs System Settings > Privacy & Security > Open Anyway. It hasn't been tested on an Intel Mac yet.

## Build

You need Apple's Command Line Tools (`xcode-select --install`).

```sh
cd "Odjezdy PID"
./build.sh        # makes Odjezdy-PID-<version>.zip in the folder above
./build.sh test   # runs the tests
```

## Website

`Website/public` is a static site on Cloudflare Workers. To deploy it, run `npx wrangler deploy` in `Website`.

## Credits

- Stop list: [PID](https://pid.cz/en/opendata/) (Prague Integrated Transport), CC BY 4.0
- Live departures: [Golemio](https://golemio.cz)
- Website font: [Barlow](https://github.com/jpt/barlow), SIL Open Font License 1.1

This is not an official PID app.
