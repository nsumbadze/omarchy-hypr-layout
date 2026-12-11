# hypr-layout

Monitor layout for the Omarchy shell. Drag monitors into place, set mode, scale,
rotation, VRR and mirroring per display, then apply. The change reverts after
15 seconds unless you keep it. A kept layout can come back on its own the next
time the same monitors are connected.

<p align="center"><img src="docs/panel.png" width="480" alt="hypr-layout panel"></p>

## Install

```sh
omarchy plugin add https://github.com/nsumbadze/omarchy-hypr-layout.git --enable
omarchy bar put io.github.nsumbadze.hypr-layout --section right
```

Remove:

```sh
omarchy plugin remove io.github.nsumbadze.hypr-layout
```

Needs Omarchy 4 (Quattro) with Hyprland 0.55 or newer. No other dependencies.

## Use

Click the monitor icon in the bar. Right-click shows each monitor's number on its
screen.

<img src="docs/identify.png" width="110" align="right" alt="Identify">

- Drag a monitor anywhere. It snaps to the nearest free edge of another one and
  lines up with it.
- Presets: Side by side, Stacked, Mirror, Laptop only, External only.
- Per monitor: on/off, resolution, refresh rate, scale (only values that divide
  the mode evenly), rotation, VRR, mirror source.
- Changed settings get a dot. Nothing changes until Apply.
- Overlaps, gaps and an all-off layout are caught before applying.
- **Config** shows the layout as `monitors.lua` and `monitors.conf` lines for
  dotfiles.

| Key | |
| --- | --- |
| Arrows / hjkl | move the selected monitor |
| Tab, 1–9 | select a monitor |
| Space | turn it on or off |
| Enter | apply, or keep after applying |
| Esc | close, or revert after applying |
| I | identify |
| R | reset |

## Profiles

Save the current draft under a name and load it later. With **Auto-switch** on,
keeping a layout also saves it as the profile for that exact set of monitors.
When those monitors are plugged in again, it is applied without asking. Monitors
are matched by make, model and serial, so a dock renaming ports doesn't matter.

Profiles live in `~/.config/hypr-layout/profiles.json`. Profiles saved by the old
hypr-layout TUI (`~/.config/hypr-layout/profiles/*.conf`) show up in the list
marked `TUI`.

## Keybindings

All commands go through `omarchy-shell hypr-layout <command>`:

| Command | |
| --- | --- |
| `toggle`, `open`, `close` | the panel |
| `identify` | numbers on screens |
| `preset <extend\|stack\|mirror\|laptop\|external>` | apply a preset |
| `profile <name>` | apply a saved profile |
| `keep`, `revert` | answer the countdown |

`preset` and `profile` still ask to keep. Example for `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + D", "Displays", { ipc = "hypr-layout.toggle" })
o.bind("SUPER + P", "Mirror displays", "omarchy-shell hypr-layout preset mirror")
```

## How it applies

All monitors change in one `hyprctl eval` of `hl.monitor()` calls, so Hyprland
never passes through a half-moved layout. Monitors coming on go first and
monitors going off go last. Names, modes and positions are checked against strict
patterns before they reach Lua.

On Keep, each monitor's mode, position, scale and rotation are saved with
Omarchy's `omarchy-hyprland-monitor-persist`, so Omarchy's own display panel and
the next login agree. Off, VRR and mirror aren't covered by that, so they come
back through the auto profile. `monitors.lua` is never written.

## Development

```sh
node --test test/     # layout logic: presets, snapping, Lua output, profiles
omarchy plugin validate .
```

`lib/Layout.js` holds all the logic and has no QML in it. The QML in
`components/` only draws and calls it.

## History

This is version 2 of [hypr-layout](https://github.com/nsumbadze/hypr-layout), my
terminal app for the same job, rebuilt as a shell plugin. The layout logic is
ported from its Go code.

| | Date |
| --- | --- |
| hypr-layout first commit ([`03d4ea4`](https://github.com/nsumbadze/hypr-layout/commit/03d4ea4)) | 2026-04-26 |
| hypr-layout repository created | 2026-04-25 |
| This plugin | 2026-12-11 |

## License

[MIT](LICENSE)
