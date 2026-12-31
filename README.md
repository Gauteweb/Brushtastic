<p align="center">
  <img src="ikon.svg" width="128" height="128" alt="Brushtastic icon">
</p>

<h1 align="center">Brushtastic</h1>

<p align="center">
  Draw temporary annotations anywhere on your Mac screen — they fade away on their own.<br>
  Zoom in on the details with a live loupe, and point things out with a laser pointer.
</p>

<p align="center">
  <img src="docs/screenshots/drawing.png" width="840" alt="Drawing mode over a sample window: toolbar at the top, with an arrow, a circle, a rectangle and a freehand line">
</p>

---

Brushtastic is a tiny macOS menu bar app for presentations, screen sharing, demos and recordings.
Press a global shortcut, draw on top of everything, and the strokes disappear by themselves a few
seconds later. When drawing mode is off, the overlay is completely click-through, so it never gets
in your way. A loupe that follows the mouse enlarges part of the screen while you keep using the app
underneath, and a laser dot or halo makes the pointer easy to follow.

## Features

### Drawing

- **Global shortcut ⌃⌥D** (Control + Option + D) toggles drawing mode from any app. Change it under
  **Settings…**.
- **Draws over everything** — every display, every Space, and full-screen apps.
- **Click-through when off** — mouse clicks go straight to the apps underneath.
- **Strokes fade out automatically** — after 3 seconds by default, adjustable from 0.5 to 10 seconds.
  Drag the slider all the way to the right and strokes **never** fade.
- **Five tools**, switched with the number keys while drawing (`5` takes a screenshot):

  | Key | Tool          | With ⇧ Shift held              |
  | --- | ------------- | ------------------------------ |
  | `1` | Freehand      | —                              |
  | `2` | Circle        | Perfect circle                 |
  | `3` | Rectangle     | Perfect square                 |
  | `4` | Straight line | Snaps to 45° angles            |
  | `6` | Arrow         | Snaps to 45° angles            |

- **Multiple displays** — a single stroke can cross from one screen to the next.
- **Colors, line widths and transparency** — red, yellow, green, blue, pink, white or black; thin,
  medium or thick; 0 %, 25 %, 50 % or 75 % transparent (handy as a highlighter). While drawing,
  `C` switches to the next color and `W` to the next line width; the toolbar shows both.
- **Undo** — `Z` or ⌘Z removes the last stroke.
- **Screenshot of a selection** — press `5` while drawing, or choose **Take Screenshot of
  Selection…** in the menu, then drag out part of the screen. The image, strokes included, is
  copied to the clipboard. Strokes stop fading while you choose the area.

### Loupe

<p align="center">
  <img src="docs/screenshots/loupe.png" width="640" alt="Round loupe enlarging part of a table in a sample window">
</p>

- **Follows the mouse** — ⌃⌥L shows or hides a round magnifier with live content.
- **Click-through** — keep clicking, scrolling and typing in the app underneath during a demo. The
  spot under the pointer is enlarged in place, so you click what you see.
- **Three zoom levels** — ⌃⌥Z switches between 2×, 3× and 4×.
- **Three sizes** — small, medium or large, under **Loupe Options** in the menu.
- **Works with and without drawing mode** — press `L` while drawing.

### Pointer highlight

<p align="center">
  <img src="docs/screenshots/pointer.png" width="840" alt="Left: laser dot with a fading trail. Right: halo around the pointer with a ring from a click">
</p>

- **Two styles** — ⌃⌥P turns on a laser dot with a short trail, or a halo around the pointer.
- **Visible clicks** — every click shows an expanding ring.
- **Click-through** — the app underneath works as normal, and no extra permission is needed.
- **Your color and size** — uses the drawing color. Style and size are under **Pointer Options** in
  the menu.

### App

- **Launch at login** — a checkbox under **Settings…**.
- **No Dock icon** — lives only in the menu bar. If the menu bar icon is hidden (behind the notch,
  or by a menu bar manager), open Brushtastic again while it is running to get the settings window.
- **Norwegian and English** — shown in Norwegian when macOS's preferred language is Norwegian
  (Bokmål, Nynorsk or "Norsk"), otherwise English.
- **No special permissions for drawing** — the shortcut does not require Accessibility access.
  Screenshots and the loupe need Screen Recording access (macOS asks the first time). macOS
  calls it "Screen & System Audio Recording", but Brushtastic does not record audio.

## Usage

<p align="center">
  <img src="docs/screenshots/menu-settings.png" width="840" alt="The menu, its Drawing Options, Loupe Options and Pointer Options submenus, and the Settings window">
</p>

| Action                         | How                                         |
| ------------------------------ | ------------------------------------------- |
| Start / stop drawing           | ⌃⌥D, or **Start Drawing** in the menu bar   |
| Choose a tool                  | `1`, `2`, `3`, `4` or `6` while drawing     |
| Next color / next line width   | `C` / `W` while drawing                     |
| Undo the last stroke           | `Z` or ⌘Z while drawing, or **Undo Last Stroke** |
| Constrain shape / line angle   | Hold ⇧ Shift while dragging                 |
| Clear everything               | Right-click while drawing, or **Clear All** |
| Exit drawing mode              | `Esc` or ⌃⌥D                                |
| Screenshot to clipboard        | `5` while drawing, or **Take Screenshot of Selection…**; drag, `Esc` cancels |
| Show / hide the loupe          | ⌃⌥L, `L` while drawing, or **Show Loupe**   |
| Next loupe zoom level          | ⌃⌥Z while the loupe is showing              |
| Highlight the pointer on / off | ⌃⌥P, or **Highlight Pointer**               |
| Change fade-out delay          | Slider under **Drawing Options** in the menu |
| Change the global shortcut     | **Settings…** in the menu, click the shortcut, press the new keys |
| Reach the menu without the icon | Open Brushtastic again, then **More Options…** |

While drawing mode is on, the screen gets a faint tint and an accent-colored border, and a toolbar
at the top of the screen shows which tool is selected.

## Installation

### Homebrew (recommended)

```sh
brew install gauteweb/tap/brushtastic
```

Homebrew builds the app from source on your Mac, so it works on both Apple silicon and Intel and
opens without any Gatekeeper warning. Start it with:

```sh
open "$(brew --prefix brushtastic)/Brushtastic.app"
```

To have it in Launchpad and Spotlight as well, link it into `~/Applications`:

```sh
mkdir -p ~/Applications
ln -sfn "$(brew --prefix brushtastic)/Brushtastic.app" ~/Applications/Brushtastic.app
```

Update or remove it with:

```sh
brew upgrade brushtastic
brew uninstall brushtastic
```

> After `brew upgrade`, quit Brushtastic and open it again. If you use **Launch at Login**, turn
> it off and on again in **Settings…** so it points to the new version.
> If screenshots, the loupe or Launch at Login stop working, see [Troubleshooting](#troubleshooting).

### Download

1. Download `Brushtastic.zip` from the [latest release](../../releases/latest).
2. Unzip it and move **Brushtastic.app** to `/Applications`.
3. The app is not notarized by Apple, so the first time you open it macOS will block it.
   Go to **System Settings → Privacy & Security** and click **Open Anyway**, or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Brushtastic.app
   ```

### Build from source

Requires macOS 14 or later and the Xcode Command Line Tools (full Xcode is not needed).

```sh
git clone https://github.com/Gauteweb/Brushtastic.git
cd Brushtastic
./build.sh
open build/Brushtastic.app
```

`build.sh` compiles the app with `swiftc`, builds the app icon from `AppIcon.png`, assembles
`build/Brushtastic.app` and signs it ad hoc. macOS then asks for Screen Recording access again
after every build; set `SIGN_IDENTITY` to a code signing certificate to avoid that.
The version number is set at the top of `build.sh`.

After changing `ikon.svg`, run `./make-icon.sh` to regenerate `AppIcon.png` and commit both.
`Package.swift` is included so the project can be opened in Xcode or built with `swift build`
during development.

> If you enable **Launch at Login**, run the app from `/Applications` — the login item points to
> the app's location, and `build/` is recreated on every build.

## Project structure

| File                                    | Purpose                                                  |
| --------------------------------------- | -------------------------------------------------------- |
| `Sources/Brushtastic/AppDelegate.swift` | Menu bar item, menu, drawing mode, display/Space changes |
| `Sources/Brushtastic/Overlay.swift`     | Transparent per-screen overlay, input, rendering         |
| `Sources/Brushtastic/StrokeStore.swift` | Strokes and shapes, fade-out animation                   |
| `Sources/Brushtastic/Tool.swift`        | Drawing tools                                            |
| `Sources/Brushtastic/Loupe.swift`       | Live magnifier that follows the mouse                    |
| `Sources/Brushtastic/Pointer.swift`     | Laser dot and halo that follow the mouse                 |
| `Sources/Brushtastic/StatusIcon.swift`  | Menu bar icon, drawn from the `ikon.svg` motif            |
| `Sources/Brushtastic/HotKey.swift`      | Global shortcut (Carbon `RegisterEventHotKey`)           |
| `Sources/Brushtastic/Shortcut.swift`    | Shortcut value: key, modifiers, display label            |
| `Sources/Brushtastic/SettingsWindow.swift` | Settings window with the shortcut recorder            |
| `Sources/Brushtastic/Settings.swift`    | User preferences (`UserDefaults`)                        |
| `Sources/Brushtastic/Localization.swift`| Norwegian and English strings                            |
| `build.sh`                              | Builds and packages the `.app` (also used by Homebrew)   |
| `make-icon.sh`                          | Renders `AppIcon.png` from `ikon.svg`                    |
| `ikon.svg`                              | App icon source                                          |
| `AppIcon.png`                           | Rendered app icon used by `build.sh`                     |
| `docs/screenshots/`                     | Images used in this README                               |

## Troubleshooting

Brushtastic is signed ad hoc, so its signature changes with every version. macOS can hold on to
the permission and login item of the old version, and the new one is then refused.

### Screenshots or the loupe do not work after an update

Brushtastic may be missing from **Screen & System Audio Recording** in System Settings, or be
turned on there without working. Reset the permission (this only affects Brushtastic):

```sh
tccutil reset ScreenCapture com.brushtastic.app
```

Then quit Brushtastic, open it again and choose **Show Loupe**. Turn Brushtastic on in System
Settings when macOS asks, and reopen the app once more.

If it is still not in the list, click **+**, press ⇧⌘G and enter the path to the app. With Homebrew
on Apple silicon that is `/opt/homebrew/opt/brushtastic/Brushtastic.app`.

### Launch at Login gives an error after an update

A login item from the old version may be left behind. Remove **Brushtastic** under **System
Settings → General → Login Items & Extensions**, or run:

```sh
osascript -e 'tell application "System Events" to delete login item "Brushtastic"'
```

Then quit and reopen Brushtastic, and turn on **Launch at Login** in **Settings…**.

### The app is not in Finder or Spotlight

Homebrew installs it outside the Applications folders. Create the link described under
[Homebrew](#homebrew-recommended).

## Known limitations

- The shortcuts for the loupe (⌃⌥L, ⌃⌥Z) and the pointer highlight (⌃⌥P) cannot be changed. Both are
  also available from the menu.
- The downloadable app is signed ad hoc and not notarized, so Gatekeeper asks for confirmation on
  first launch. Installing with Homebrew avoids this.
- The downloadable app is for Apple silicon only. On an Intel Mac, install with Homebrew or build
  from source.

## License

Brushtastic is released under the [MIT License](LICENSE).
