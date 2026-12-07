# omarchy-plugins

Personal plugins and scripts for [Omarchy](https://omarchy.org/): shell (Quickshell bar) widgets and Hyprland helpers.

## Plugins

### workspace-title (`cyrus.workspace-title`)

A bar label naming the active workspace, to keep track of what each workspace is for.

- **Left-click**: rename the workspace. Enter saves, Esc cancels, an empty name clears it.
- **Middle-click**: clear the name.
- **Right-click**: cycle the display mode:
  - `auto`: the name, or the active window's title if there is no name
  - `both`: `name · window title`, with the window title dimmed and cut off first
  - `name`: the name only
  - `window`: the window title only

Names persist per workspace in `~/.local/state/omarchy/workspace-titles.json`.

Settings (in `~/.config/omarchy/shell.json`, or via `omarchy bar set cyrus.workspace-title <key> <value>`):

| Key        | Default | Meaning                                  |
|------------|---------|------------------------------------------|
| `display`  | `auto`  | `auto`, `both`, `name` or `window`       |
| `maxWidth` | `240`   | Maximum label width in pixels            |

To rename from a key binding, have it run `omarchy-shell cyrus.workspace-title toggle`.

### window-grid and window-overview

- **Super+Ctrl+G** switches the active workspace to Dwindle and arranges its windows in a grid of native Hyprland tiles. Four windows make a 2×2 grid. Drag shared borders to resize adjacent tiles together.
- **Super+Ctrl+Shift+Tab** opens an overview of the current workspace with app icons and window titles. Click a card or use the arrow keys and Enter to focus it. Escape closes the overview.

Both helpers need Python 3 and Hyprland 0.56 with Omarchy's Lua configuration. The overview also needs `python-gobject` and `gtk4`.

```bash
ln -s ~/code/omarchy-plugins/window-grid/window-grid ~/.local/bin/window-grid
ln -s ~/code/omarchy-plugins/window-overview/window-overview ~/.local/bin/window-overview
```

Add these bindings to `~/.config/hypr/bindings.lua`. Replace any existing Super+Ctrl+G entry.

```lua
o.rebind("SUPER + CTRL + G", "Tile windows in a grid", os.getenv("HOME") .. "/.local/bin/window-grid")
o.bind("SUPER + CTRL + SHIFT + TAB", "Workspace window overview", os.getenv("HOME") .. "/.local/bin/window-overview")
hl.window_rule({
  match = { class = "local[.]omarchy[.]WindowOverview" },
  float = true,
  center = true,
})
```

### window-preview (`cyrus.window-preview`)

A live grid of the focused workspace's windows, drawn as an overlay inside the
Omarchy shell (Quickshell). Each tile is a real, moving `ScreencopyView` of the
window, with the window's title underneath. A workspace switcher sits above
the grid: click a number to switch workspace without
closing the overlay. Each number carries one dot per window on that workspace
(five dots means five or more). Drag a tile onto a number to move that window
there; the overlay stays where it is.

The heading above the grid is also the workspace rename field. Click it to turn
it into an input with a "window title" checkbox: type a name and press Enter (or
click away) to save it; an empty name falls back to showing the current
window's title. Names are shared with the workspace-title bar widget through
`~/.local/state/omarchy/workspace-titles.json`; the checkbox is stored in
`~/.local/state/omarchy/window-preview.json`.

The overlay is sticky: clicking the backdrop or pressing Escape does not close
it. Only the Super tap (or `omarchy-shell shell toggle cyrus.window-preview`)
closes it.

The overlay never takes the keyboard, except while the rename field is in use.
Rest the pointer on a tile and that window is focused, so whatever you type
goes to it without leaving the preview. Pointer warps (`cursor:no_warps`) are
switched off while the overlay is open, because Hyprland would otherwise move
the pointer onto the real window, under a different tile; the previous value
is put back when it closes. With `misc:on_focus_under_fullscreen = 1`, pointing
at a window while another is maximized hands the maximized state to it.

The overlay is opaque: it draws a blurred, still copy of the current wallpaper,
dimmed and washed with a touch of white, so it needs no Hyprland blur settings.
(Blurring the live desktop flickered, because focusing a window from the grid
resizes the windows behind it.) Tiles are keyed by window address, so a tile's
live capture survives focus changes instead of being rebuilt.
Tiles are ordered by when each window was opened (Hyprland's `stableId`), oldest
first, so a window keeps its place for as long as it lives and a new one goes
last. The round × on a tile's top right corner closes that window, like
**Super+W**; so does a middle-click anywhere on the tile. After a close from the
grid the other tiles keep their slots and sizes, leaving a gap, until the
pointer has been off the tiles for 400 ms, so a second click cannot land on a
tile that slid under the pointer.

The first nine tiles carry a number on their top left corner. While the overlay
is open on the focused monitor, **Super+1** to **Super+9** act as a click on that
tile instead of switching workspace; with it closed they switch workspace as
usual. `super-tap.lua` rebinds those nine keys to do this, and tells the two
cases apart by looking for the overlay's layer (`cyrus-window-preview`).
Click a tile to focus that window and set it to full width, like
**Super+Alt+F**; the overlay then closes. Keys pressed in the overlay go to the
focused window, so arrows, number keys and Enter do nothing to the overlay.

A single tap of Super toggles it. Hyprland release binds cannot do this
reliably: a release bind on `Super_L` is only shadowed when another *bind*
fires, so Super plus a key that an application handles still fired it. The tap
is instead detected in the Hyprland Lua config from raw key events
(`hl.on("input.keyboard.key", ...)`) by `window-preview/hypr/super-tap.lua`:
copy it to `~/.config/hypr/super-tap.lua` and add `require("hypr.super-tap")`
to `~/.config/hypr/bindings.lua`. It counts a tap
only when Super goes down and up within 400 ms with no other key pressed, the
pointer still, and no change of workspace or focused window in between. Nothing
is consumed, so Super chords behave as before.

```bash
cp -r ~/code/omarchy-plugins/window-preview ~/.config/omarchy/plugins/cyrus.window-preview
omarchy plugin enable cyrus.window-preview
omarchy restart shell
```

`omarchy-shell shell toggle cyrus.window-preview` also works on its own, which
is handy for trying the overlay without the tap binding.

Run `hyprctl reload` and `hyprctl configerrors` after saving.

### notifications (`cyrus.notifications`)

A clone of Omarchy's `omarchy.notifications` service with short-lived toasts. Every notification — including **Critical** ones, which upstream leaves on screen forever — clears itself after five seconds. Cards restored from `~/.local/state/omarchy/notifications/live.json` after a shell restart get the same five-second grace. Change the five constants in `notifications/Service.qml` (`lowDuration`, `normalDuration`, `criticalDuration`, `maxDuration`) and `RESTORE_GRACE` in `notifications/Store.js` to tune it.

```bash
ln -s ~/code/omarchy-plugins/notifications ~/.config/omarchy/plugins/cyrus.notifications
omarchy restart shell
```

Cloning disables the built-in `omarchy.notifications` in `~/.config/omarchy/shell.json`. Keep `manifest.json`'s `omarchy.clonedFrom` value so Do Not Disturb and `omarchy-shell notifications …` keep routing to the clone.

### tray (`cyrus.tray`)

A clone of `omarchy.tray` that fills the bar with as many tray icons as fit instead of hiding them behind the chevron. The chevron only appears when there is overflow (or when a widget lives in the tray section). Settings go in this widget's `shell.json` entry:

| Key            | Default | Meaning                                                        |
|----------------|---------|----------------------------------------------------------------|
| `reservedWidth`| `900`   | Bar space left for everything except the tray, in pixels        |
| `maxVisible`   | `0`     | Explicit icon limit; `0` derives it from the screen width       |

```json
{ "id": "cyrus.tray", "reservedWidth": 900 }
```

Pinned icons (set from the manage popup) always show first. With no chevron, open the pin/hide popup with **Ctrl+right-click** on an inline icon; a plain right-click still opens the app's own menu.

```bash
ln -s ~/code/omarchy-plugins/tray ~/.config/omarchy/plugins/cyrus.tray
omarchy restart shell
```

Keep `manifest.json`'s `omarchy.clonedFrom: "omarchy.tray"` so the bar still recognises it as the system tray.

### discord (`cyrus.discord`)

A permanent bar icon for Discord. Discord here is a Chromium web app (`omarchy-launch-webapp https://discord.com/channels/@me`), and web apps never register a `StatusNotifierItem`, so there is no tray icon to pin. Clicking this icon focuses the existing Discord window or launches the web app. The icon defaults to `omarchy-discord`; override it with an `icon` setting in the widget's `shell.json` entry.

```bash
ln -s ~/code/omarchy-plugins/discord ~/.config/omarchy/plugins/cyrus.discord
omarchy plugin enable cyrus.discord --section right
omarchy restart shell
```

## Helpers

### screensaver-mouse-dismiss

Omarchy's screensaver exits on keyboard input or focus loss, but ignores mouse movement. This helper polls `hyprctl cursorpos` and closes the screensaver after about 15 px of pointer travel. It ignores motion during the first second after launch (window/focus jitter) and will not dismiss a locked session.

Install the helper:

```bash
mkdir -p ~/.local/bin
ln -s ~/code/omarchy-plugins/screensaver-mouse-dismiss/mouse-dismiss-screensaver ~/.local/bin/mouse-dismiss-screensaver
```

Add this to `~/.config/hypr/autostart.lua`:

```lua
o.exec_on_start(os.getenv("HOME") .. "/.local/bin/mouse-dismiss-screensaver")
```

Run `hyprctl reload` and `hyprctl configerrors` after saving.

The idle lock timeout is set separately in `~/.config/omarchy/shell.json`, in seconds:

```json
"idle": {
  "screensaver": 150,
  "lock": 1500
}
```

That makes the lock timeout 25 minutes, 5x the 300-second default. `idle.screensaver` controls the blank screen independently.

## Install

Each shell plugin lives in its own folder, so install by copying (or symlinking) that folder into the shell's plugin directory:

```bash
git clone https://github.com/Cyronius/omarchy-plugins.git ~/code/omarchy-plugins
cp -r ~/code/omarchy-plugins/workspace-title ~/.config/omarchy/plugins/cyrus.workspace-title
omarchy plugin enable cyrus.workspace-title --after omarchy.workspaces
omarchy restart shell
```

After editing a plugin's QML, run `omarchy restart shell`. The shell's hot-reload notices the change but can keep running the old code.
