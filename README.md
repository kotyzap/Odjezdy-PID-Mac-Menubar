<div align="center">

<img src="docs/img/icon.png" width="96" alt="">

# Odjezdy PID – Mac Menubar

**Your next Prague tram, metro, bus or train, live in the Mac menu bar or the Ubuntu top bar.**

Neoficiální aplikace od [4xs.dev](https://www.4xs.dev)

[![Mac version](https://img.shields.io/github/v/release/kotyzap/Odjezdy-PID-Mac-Menubar?label=Mac%20version&color=0d5499)](https://github.com/kotyzap/Odjezdy-PID-Mac-Menubar/releases/latest)
![macOS 13 or newer](https://img.shields.io/badge/macOS-13%2B-00985f)
![Ubuntu 24.04 and 26.04](https://img.shields.io/badge/Ubuntu-24.04%20%7C%2026.04-e95420)
![Free](https://img.shields.io/badge/price-free-f5b21a)

### [Download and setup: odjezdypid.4xs.dev](https://odjezdypid.4xs.dev)

[![A big mouse pointer clicks the departures in the menu bar and a panel opens](docs/img/demo.gif)](https://odjezdypid.4xs.dev)

</div>

## What you see

One stop shows up to three departures:

```
🚋 22 - 5 min    🚋 23 - 9 min    🚋 22 - 14 min
```

Two stops sit side by side:

```
Malostranská 🚋 22 - 3 min  🚋 12 - 6 min │ Anděl 🚇 B - 12 min
```

Click them for the panel:

<table>
  <tr>
    <th>Departures</th>
    <th>Settings unfold below</th>
  </tr>
  <tr>
    <td valign="top"><img src="docs/img/panel.png" width="400" alt="Panel with live departures from Malostranská and Anděl, with delays"></td>
    <td valign="top"><img src="docs/img/settings.png" width="400" alt="The same panel with settings: stops, lines, time format, limit and number of departures"></td>
  </tr>
</table>

## What it does

| | |
|---|---|
| 🚌 🚋 🚇 🚆 🚎 ⛴️ 🚞 | Buses, trams, metro, trains, trolleybuses, ferries and the funicular |
| 📍 | One stop or two, each with its own direction and lines |
| ⏱️ | Minutes left, the time, or both in turn, with live delays |
| 🚶 | Hides departures you can't catch any more. You set the limit |
| 🔎 | Finds a stop by its name or by a line number |
| 🎁 | Works for 5 minutes without a key, so you can try it first |
| 🔒 | Your key stays in your Mac's Keychain, or in the system keyring on Ubuntu |

## Install on a Mac

| 1. Unzip | 2. Close the warning | 3. Allow it | 4. Pick your stop | 5. Add your free key |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/img/step-1.png" width="160" alt="Finder window with the app"> | <img src="docs/img/step-2.png" width="130" alt="macOS warning with the buttons Move to Trash and Done"> | <img src="docs/img/step-3.png" width="160" alt="Open Anyway in Privacy &amp; Security"> | <img src="docs/img/step-4.png" width="130" alt="The app during the live trial"> | <img src="docs/img/step-5.png" width="130" alt="The app's page with four steps to a free key"> |
| [Download the .zip](https://github.com/kotyzap/Odjezdy-PID-Mac-Menubar/releases/latest) and drag the app to Applications | Open the app and click **Done**, not Move to Trash | System Settings > Privacy & Security > **Open Anyway** | The live trial runs for 5 minutes | See below |

macOS shows the warning because the app isn't registered with Apple, which is a paid service. The app hasn't been tested on an Intel Mac yet.

## Install on Ubuntu

Made for Ubuntu 24.04 and 26.04 with the standard desktop.

1. Save [Odjezdy-PID-Ubuntu.deb](https://odjezdypid.4xs.dev/Odjezdy-PID-Ubuntu.deb) in Downloads.
2. Open Terminal and run:

   ```sh
   sudo apt install ~/Downloads/Odjezdy-PID-Ubuntu.deb
   ```

3. Open **Odjezdy PID** from your applications and pick your stop.

A click in the top bar opens a menu with the departures, and the settings open in a window. The line numbers in the menu get their colors when you next log in to Ubuntu.

![Ubuntu with departures in the top bar, the open menu and the settings window](docs/img/ubuntu.png)

The Ubuntu version is new. So far it's been tested on a server running both Ubuntu desktops, not on a physical computer, and not with a real Golemio key.

## Get a free Golemio key

Live departures come from Golemio, Prague's data platform.

1. [Sign up at Golemio](https://api.golemio.cz/api-keys/auth/sign-up) with your email and a password.
2. Open the email from Golemio and confirm your registration.
3. [Sign in](https://api.golemio.cz/api-keys/), create a new API key and copy all of it.
4. In Odjezdy PID, click **Get a free key**, paste it into the **API key** field and click **Save key**.

## Website

[odjezdypid.4xs.dev](https://odjezdypid.4xs.dev) has a working demo with live departures, in Czech and English, and follows your light or dark theme. Visitors on Ubuntu see it as an Ubuntu desktop.

| Light | Dark |
|:---:|:---:|
| ![The website in the light theme](docs/img/website-light.png) | ![The website in the dark theme](docs/img/website-dark.png) |

![The website as an Ubuntu desktop](docs/img/website-ubuntu.png)

<details>
<summary>More pictures of the website</summary>

| Settings in the demo | Setup steps | Phone |
|:---:|:---:|:---:|
| <img src="docs/img/website-settings.png" width="380" alt="Settings in the website's demo"> | <img src="docs/img/website-install.png" width="380" alt="Setup steps on the website"> | <img src="docs/img/website-phone.png" width="130" alt="The website on a phone"> |

</details>

## For developers

<details>
<summary>Build the Mac app</summary>

You need Apple's Command Line Tools (`xcode-select --install`).

```sh
cd "Odjezdy PID"
./build.sh        # makes Odjezdy-PID-<version>.zip in the folder above
./build.sh test   # runs the tests
```

</details>

<details>
<summary>Build the Ubuntu app</summary>

It's written in Python with GTK. Building the package works on a Mac or Linux and needs [nFPM](https://nfpm.goreleaser.com) (`brew install nfpm`).

```sh
cd "Odjezdy PID Ubuntu"
./build.sh        # makes Odjezdy-PID-Ubuntu.deb in the folder above
./build.sh test   # runs the tests
```

</details>

<details>
<summary>Run the website</summary>

The page is in `Website/public` and runs on Cloudflare Workers. To deploy it, run `npx wrangler deploy` in `Website`.

- The demo starts with a bigger station near the visitor. `Website/src/worker.js` picks it from Cloudflare's approximate position of their network, which it doesn't store, and falls back to Smíchovské nádraží.
- "Try your location now" finds the nearest stop in the browser and sends only the stop number.
- Live departures need a Golemio key as the Worker secret `GOLEMIO_KEY`. Without it the page shows made-up times.
- The app's 5-minute trial uses the same Worker, with a daily limit for each network.
- `python3 stops.py` updates the stop lists.

</details>

| Folder | What's inside |
|---|---|
| `Odjezdy PID/` | The Mac app, in Swift |
| `Odjezdy PID Ubuntu/` | The Ubuntu app, in Python |
| `Website/` | The website and its Worker |
| `docs/img/` | Pictures of the app and the website |

## Credits

- Stop list: [PID](https://pid.cz/en/opendata/) (Prague Integrated Transport), CC BY 4.0
- Live departures: [Golemio](https://golemio.cz)
- Fonts: [Barlow](https://github.com/jpt/barlow) on the website and in the Ubuntu line numbers, SIL Open Font License 1.1, and [Ubuntu Sans](https://github.com/canonical/Ubuntu-Sans-fonts) on the website, Ubuntu Font Licence 1.0

This is not an official PID app. Mac is a trademark of Apple Inc. and Ubuntu is a trademark of Canonical Ltd. Neither company is connected with it.
