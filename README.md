# hypr-layout

![hypr-layout](preview.png)

A drop-in replacement for Omarchy's Display panel. Everything the built-in
panel does, plus:

- **Keep or revert.** A resolution, refresh rate, rotation, layout, VRR, preset
  or profile change asks to be kept and goes back after 15 seconds if you don't
  answer. A black screen fixes itself.
- **VRR** per display: off, on, or fullscreen only.
- **Presets** for the shown display: Extend, Stack, Mirror (any display, not
  only the laptop's), Only this (turns the others off).
- **Profiles.** Save a layout and apply it in one click.
- **Auto-switch.** A kept layout is remembered for that exact set of monitors
  and applied when they're connected again. Dock at the desk and the laptop
  screen goes off; undock and it comes back. Monitors are matched by make, model
  and serial, so docks renaming ports don't matter.
- **Identify.** Each display's number on its screen.

<p align="center">
  <img src="docs/panel.png" width="300" alt="hypr-layout panel">
  &nbsp;&nbsp;
  <img src="docs/confirm.png" width="300" alt="Keep or revert">
</p>

## Install

```sh
omarchy plugin add https://github.com/nsumbadze/omarchy-hypr-layout.git --enable
```

It takes the built-in Display panel's place in the bar and its keybindings.
Remove it and the built-in comes back:

```sh
omarchy plugin remove io.github.nsumbadze.hypr-layout
```

Needs Omarchy 4 (Quattro). No other dependencies.

## Use

Click the display icon in the bar. Everything works like the built-in panel:
j/k between rows, h/l along a row, Enter to pick, r to rotate, ctrl+h/j/k/l to
move the shown display in the layout. Added:

| | |
| --- | --- |
| Enter / Esc on the Keep row | keep / revert |
| i | identify |
| Right-click a profile | delete it |

Commands, for keybindings (`omarchy-shell omarchy.monitor <command>`):

| Command | |
| --- | --- |
| `preset <extend\|stack\|mirror\|only>` | apply a preset to the focused display |
| `profile <name>` | apply a saved profile |
| `vrr <0\|1\|2>` | VRR on the focused display |
| `keep`, `revert` | answer the countdown |
| `identify` | numbers on screens |

```lua
o.bind("SUPER + P", "Mirror displays", "omarchy-shell omarchy.monitor preset mirror")
```

Settings (`omarchy bar set io.github.nsumbadze.hypr-layout <key> <value>`):
`autoSwitch` (true), `confirmSeconds` (15).

## Profiles

Stored in `~/.config/hypr-layout/profiles.json`. Profiles from the old
hypr-layout TUI (`~/.config/hypr-layout/profiles/*.conf`) show up next to them.

## How it works

Resolution, refresh, scale, rotation and layout go through Omarchy's own
commands, as in the built-in panel. VRR, presets and profiles are one
`hyprctl eval` of `hl.monitor()` calls, with names, modes and positions checked
before they reach Lua. Before a risky change the panel keeps a snapshot of every
monitor; Revert applies it in one step and saves it back to Omarchy's monitor
settings.

## Development

```sh
node --test test/     # presets, snapping, Lua output, profiles
omarchy plugin validate .
```

`Panel.qml` and `lib/Model.js` start from Omarchy's Display panel. hypr-layout's
parts are `lib/Layout.js`, `components/`, `Service.qml` and the sections marked
in `Panel.qml`.

## History

hypr-layout started as a terminal app,
[nsumbadze/hypr-layout](https://github.com/nsumbadze/hypr-layout). Presets,
profiles, VRR, mirroring and safe apply come from it.

| | Date |
| --- | --- |
| hypr-layout first commit ([`03d4ea4`](https://github.com/nsumbadze/hypr-layout/commit/03d4ea4)) | 2026-04-26 |
| hypr-layout repository created | 2026-04-25 |
| This plugin | 2026-12-11 |

## License

[MIT](LICENSE). Contains code from [Omarchy](https://github.com/basecamp/omarchy)'s
Display panel, MIT, Copyright (c) David Heinemeier Hansson.
