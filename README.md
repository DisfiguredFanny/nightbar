<p align="center">
  <img src=".github/assets/icon.png" width="128" height="128" alt="Nightbar icon">
</p>

<h1 align="center">Nightbar</h1>

<p align="center">
  <strong>A black menu bar for macOS.</strong><br>
  White icons on solid black, on any wallpaper. The notch disappears, your wallpaper stays untouched.
</p>

<p align="center">
  <a href="https://nightbar.app">nightbar.app</a> ·
  <a href="#install">Install</a> ·
  <a href="https://github.com/philfreshman/nightbar/releases">Releases</a>
</p>

<p align="center">
  <img src=".github/assets/demo.gif" width="830" alt="A Mac desktop with a violet wallpaper. The cursor opens the Nightbar menu and switches Nightbar on: the menu bar turns black with white icons and the notch disappears. Then it switches on rounded corners below the bar, and switches Nightbar off again.">
</p>

## Why Nightbar

- **Readable at a glance.** White icons on solid black, whatever the wallpaper.
- **The notch blends in.** The cut-out disappears into one clean edge.
- **Your wallpaper stays yours.** Never edited or replaced. Turn Nightbar off and it is all back.

## How it works

Nightbar puts a black strip behind the menu bar, just above the wallpaper. macOS sees black behind the bar and draws it black with white icons.

On a light wallpaper, macOS may still tint the bar grey and draw black text, and with Reduce Transparency on it paints the bar a solid grey. A see-through layer over the menu bar turns the grey black and the text white; clicks pass straight through it. This layer uses private Core Animation parts, so a future macOS may break it; the strip keeps working either way.

Works on every display and in every Space. Full-screen apps are left alone.

On macOS 26 and later the Dock can turn black too. Its glass blurs whatever sits behind it, so Nightbar puts a black shape just inside the glass, and the Dock takes the menu bar's background color, or one of its own. A Dock that hides automatically is left alone.

## Settings

On or off, launch at login, rounded corners under the bar, colors, coloring the Dock, quit. That is the whole menu.

Black with white icons is the default. Under Colors… you can pick another background, and another text color, for the dark and the light menu bar; macOS picks which one shows from the wallpaper. Leave the text color automatic and Nightbar takes black or white, whichever reads better on your background. The rounded corners stay black. Colored icons, such as a red recording dot, take your colors too, and on a background other than black the notch shows. The Dock has its own section there: keep the menu bar's background color or pick another, and make it partly transparent to let some of the Dock's glass show through.

## Install

[Download Nightbar.dmg](https://github.com/philfreshman/nightbar/releases/latest/download/Nightbar.dmg), open it and drag Nightbar to Applications. Nightbar is signed and notarized by Apple, so macOS opens it without a warning.

Or install it from Terminal. This puts Nightbar in Applications and opens it:

```bash
curl -fsSL https://nightbar.app/install.sh | bash
```

Needs macOS 14 or later.

## Updates

Nightbar checks for updates once a day and asks before it installs one. To check now, choose Check for Updates… in its menu. Updates come through [Sparkle](https://sparkle-project.org), and Nightbar installs only updates signed with its own key.

### Beta

Nightbar (beta) gets new features before a release. It is a separate app: download `Nightbar-beta.dmg` from the newest pre-release on the [Releases](https://github.com/philfreshman/nightbar/releases) page. It updates only to newer betas, and Nightbar itself never installs a beta. You can keep both installed, but only one runs at a time: opening one quits the other.

## Development

Needs macOS 14+ and Xcode 26+.

```bash
swift test
```

```bash
./scripts/build-app.sh && open build/Nightbar.app
```

A local build counts as Nightbar itself, so it offers the latest release as an update. Use `swift run`, which doesn't check for updates, or `CHANNEL=beta ./scripts/build-app.sh` for a build next to the installed app.

Branches, the website and releases are covered in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT with the [Commons Clause](https://commonsclause.com/). You may use, change and share Nightbar, but not sell it, or a product or service whose value comes mainly from it, without written permission from Phil Freshman. Version 1.0.1 and earlier were released under plain MIT. See [LICENSE](LICENSE).
