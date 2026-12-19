# hypr-layout

![hypr-layout](preview.png)

A drop-in replacement for Omarchy's Display panel. Everything the built-in
panel does, plus:

- **Keep or revert.** A resolution, refresh rate, rotation, layout, VRR, preset
  or profile change asks to be kept and goes back after 15 seconds if you don't
  answer, also when the shell restarts or you log out before answering.
- **VRR** per display: off, on, or fullscreen only.
- **Presets** for the shown display: Extend, Stack, Mirror (any display, not
  only the laptop's), Only this (turns the others off).
- **Profiles.** Save a layout and apply it in one click.
- **Auto-switch.** A kept layout is remembered for that exact set of monitors
  and applied at login, when they're connected again, after waking from sleep
  and when the lid opens or closes. Dock at the desk and the laptop screen goes
  off; undock and it comes back. Monitors are matched by make, model and
  serial, so docks renaming ports don't matter. It never runs
  while a change waits for Keep, never turns on a laptop screen that is off (the
  lid may be shut), and never applies a layout that leaves no screen on. Turn it
  off with `autoSwitch false`: saved layouts are then neither applied nor saved.
- **Identify.** Each display's number on its screen.
- **Workspaces** on each display's box in the layout: the ones it holds now,
  the one it shows in the accent color. Hover a box for its block of ten
  (Omarchy gives every monitor its own: 1-10, 11-20, ...).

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
| Enter on the Keep row | the selected choice (Revert is selected first) |
| i | identify |
| u on a manual profile | open the profile editor |
| Right-click a profile, or x on it | delete it, after Cancel or Delete (Esc cancels) |

After changing a display, click **Keep** at the top of the panel before the
countdown ends. The buttons stay visible while you scroll.

Under **Profiles**, choose **+ Create profile** to start with your current
layout or **Edit** to open a saved manual profile. Enter a name and select a
display to adjust its mode, scale, rotation, VRR or mirror settings. **Save**
updates the profile, including its name. **Cancel** discards your edits.
Neither changes the desktop. Click **Apply** to try the saved settings and
**Keep** to retain them. Auto-switch manages automatic profiles.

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

## Files

| File | |
| --- | --- |
| `~/.config/hypr-layout/profiles.json` | saved and automatic profiles; made the first time one is saved |
| `~/.local/state/hypr-layout/pending.json` | the layout to go back to while a change waits for Keep; removed once kept or reverted |
| `~/.local/state/hypr-layout/pending.json.bad` | an undo file that couldn't be used, set aside |
| Omarchy's monitor settings | written by Omarchy's own commands, as in the built-in panel |
| `~/.local/state/omarchy/monitors/workspaces` | Omarchy's workspace block for each monitor; only read |

If `profiles.json` isn't valid JSON, hypr-layout leaves it alone and saves no
profiles until it is fixed. Profiles from the old hypr-layout TUI
(`~/.config/hypr-layout/profiles/*.conf`) show up next to the saved ones.

## How it works

Resolution, refresh, scale, rotation and layout go through Omarchy's own
commands, as in the built-in panel. VRR, presets and profiles are one
`hyprctl eval` of `hl.monitor()` calls, with names, modes and positions checked
before they reach Lua.

Omarchy's commands save what they set right away, so before a risky change the
panel writes every monitor's current settings to `pending.json`, and the change
runs only once that write has succeeded. Revert applies the snapshot in one
step and saves the monitors that are on through Omarchy. The file is removed
only after both worked; if anything fails, or the shell restarts or the session
ends during the countdown, it is applied when the shell starts again. A snapshot
is never applied to a different set of monitors: if one is plugged in or out
during the countdown, the current layout stays and you get a notification.

If a revert fails, the old layout stays in `pending.json` and the panel asks
Keep or Revert again; no other change can be made until you choose. A new undo
file is never written over an existing one.

For waking from sleep and the lid, the service listens to logind on the
system bus with `gdbus monitor`, as Omarchy's own monitor watcher does, and
runs the same check as when a monitor is plugged in or out.

Remove the plugin only after answering a countdown: once it's gone nothing
reverts an unanswered change.

## Development

```sh
node --test test/     # presets, snapping, Lua output, profiles, rollback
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

[MIT](LICENSE). Contains code from [Omarchy](https://github.com/omacom/omarchy)'s
Display panel, MIT, Copyright (c) David Heinemeier Hansson.
