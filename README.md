# omarchy-macos

Hyprland/Omarchy-style tiling for Apple Silicon macOS, built from native tools:
[AeroSpace](https://github.com/nikitabobko/AeroSpace) for tiling,
[skhd](https://github.com/koekeishiya/skhd) for hotkeys and
[SketchyBar](https://github.com/FelixKratz/SketchyBar) for the bar.
[JankyBorders](https://github.com/FelixKratz/JankyBorders) is optional. The goal
is that Omarchy muscle memory works on a Mac.

- Key map: [SHORTCUTS.md](SHORTCUTS.md)
- Exact behavior: [SPEC.md](SPEC.md)
- Contributing: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)

## Requirements

- An Apple Silicon Mac with [Homebrew](https://brew.sh).
- Xcode Command Line Tools (`xcode-select --install`). The Swift helpers (the
  desktop cheat sheet, Control-arrow navigation, off-screen window recovery)
  are compiled at install time and are skipped without `swiftc`.
- [Raycast](https://www.raycast.com) for `L⌥+Space`. Turn off Raycast's own
  Option-Space hotkey so the two don't compete.
- Accessibility permission for AeroSpace, skhd and the Omarchy helper apps.
  macOS asks on first use; `./omarchy.sh accessibility` reports stale grants.

## Install, update, remove

```sh
./omarchy.sh install                          # first install
OMARCHY_ENABLE_BORDERS=1 ./omarchy.sh install # with focused-window borders
./omarchy.sh refresh                          # apply changes after pulling updates
./omarchy.sh status                           # check services
./omarchy.sh revert                           # remove everything
```

Install backs up your existing AeroSpace, skhd, SketchyBar and borders configs
to `~/.omarchy-macos-backup`. `revert` restores them and uninstalls the
packages. It also deletes `~/.config/aerospace`, including your saved window
layout.

## Daily use

**Keys.** Left Option (`L⌥`) is Omarchy's Super key in every app, including
terminals. Right Option stays normal macOS input, so Option-arrow text
navigation and terminal Meta still work through it. When an app needs both
Option keys or all shortcuts off, press `Fn+Escape` to toggle Native Input;
the bar shows `Native Input` until you toggle it back. `⌘+Tab` is the normal
macOS app switcher.

**Workspaces.** Each display has its own ten workspaces. The built-in display
is slot `0` (`01`–`09`, `00`); external displays are slots `1`–`3`.
Number-row shortcuts act on the display under the mouse. The built-in display's
first six workspaces are named, and these apps belong to them:

| Workspace | Name | Apps |
|---|---|---|
| 01 | Mail | Apple Mail, Gmail app |
| 02 | Msg | Messages, Signal, Google Chat |
| 03 | Music | Spotify, Music |
| 04 | Terms | Ghostty, WezTerm, Warp, iTerm2 |
| 05 | Editors | Zed, Antigravity |
| 06 | Agents | Claude, Claude Duet, Gemini, ChatGPT |

**Assigned apps only appear on their workspace.** Any window of an assigned app
goes to that app's workspace: a launch, a window opened in the background, or a
window that comes back after you hid the app or minimized it. If you launched
it, your view follows. If you didn't, the window moves and your view stays put.
The exception is a window you moved yourself with `L⌥+Shift+number` or
`L⌥+Shift+Control+Arrow`: that window's home is wherever you put it, and new
windows it opens with `⌘+N` stay beside it. A restore puts everything back on
its assigned workspace.

**Other new windows.** When you launch an unassigned app, its window stays
where it opens and your view follows, unless it opens on a named workspace; then
it moves to the nearest empty unnamed workspace. Only real launches move: the
app must be frontmost on the workspace you are looking at, with no older window
there. So `⌘+N` splits beside the existing window and background apps' popups
stay put. This works the same from the Dock, Spotlight, Raycast and the
shortcuts.

Dialogs float where they appear, for any app, and closing a window never jumps
you back. 1Password, Touch ID prompts and Steam notifications stay on the
current workspace. A floating window that reopens off-screen is centered on its
display.

**Bar.** SketchyBar is hidden until `L⌥+Z`. It appears on its own to show
`Restoring windows`, `Restore incomplete`, `Native Input` or an `AX:`
permission warning.

## Saved layouts

Your window layout is saved automatically: shortly after windows open or
move, every 15 minutes, and once more at logout or shutdown. At login it is
restored before new saves are allowed, so login-time windows can't overwrite
it.

If some saved windows don't come back, the bar shows `Restore incomplete`.
Arrange things how you want and run `./omarchy.sh save-window-state` to accept
the layout.

```sh
./omarchy.sh save-window-state     # save the current layout now
./omarchy.sh restore-window-state  # put windows back where they belong now
./omarchy.sh repair-spaces         # move windows off disconnected displays
```

Known issue: after a very slow login, apps can open after the restore has
given up. Assigned apps still go to their workspaces, but unassigned apps stay
where macOS opens them and that layout can replace the saved one. See
[#4](https://github.com/zdrummond/omarchy-macos/issues/4).

## Control-arrow word navigation

`⌃+Left/Right` moves by word and `⌃+⇧+Left/Right` selects by word, as on Linux.
This replaces macOS's Control-arrow Space switching; `revert` restores it. The
helper must pass a timed test run before it can be enabled:

```sh
./omarchy.sh control-word-navigation canary 60
./omarchy.sh control-word-navigation enable
./omarchy.sh control-word-navigation status
./omarchy.sh control-word-navigation disable
```

A pass counts only for the exact helper build, so a rebuilt helper needs a new
canary. If macOS disables the helper's event tap, it exits and your keyboard
works normally.

## Troubleshooting

| Symptom | Try |
|---|---|
| All shortcuts stopped working | `./omarchy.sh secure-input` (or `--watch`). A stuck password field or terminal can hold macOS Secure Input, which hides keys from every hotkey tool. |
| Windows don't move, or the bar shows `AX: …` | `./omarchy.sh accessibility`, then remove and re-add the named app under System Settings → Privacy & Security → Accessibility. |
| `⌘+Tab` to an app shows nothing | The app is running with no windows. Click its Dock icon, or quit it with `⌘+Q`. |
| Windows on the wrong workspaces after login | `./omarchy.sh restore-window-state` |
| Shortcut cheat sheet missing | `./omarchy.sh shortcuts-widget` |
| Anything else | `tail -n 200 /tmp/omarchy_window_state.log` shows every placement, save, restore and workspace change. |

## Commands

| Command | Does |
|---|---|
| `install` | Install packages and configuration |
| `refresh` | Rewrite configuration and restart services without reinstalling |
| `status` | Show install and service status |
| `save-window-state` | Save the current layout |
| `restore-window-state` | Restore the saved layout now |
| `repair-spaces` | Move windows off detached-display workspaces |
| `shortcuts-widget` | Rebuild the desktop cheat sheet |
| `secure-input [--watch [seconds]]` | Show the Secure Input owner |
| `accessibility` | Show Accessibility grants that need redoing |
| `control-word-navigation canary [seconds]\|enable\|disable\|status` | Manage Control-arrow navigation |
| `revert` | Undo everything |

`./install.sh <command>` also works.

## Optional: CuaDriver

`scripts/install-cua-driver-local.sh` installs
[CuaDriver](https://github.com/trycua/cua), a computer-use driver. It is
unrelated to window management and is never run by `install`.

```sh
scripts/install-cua-driver-local.sh --download-latest      # download, verify, install
scripts/install-cua-driver-local.sh /path/to/release.tar.gz
scripts/install-cua-driver-local.sh /path/to/CuaDriver.app
```

It verifies the app signature and Apple Developer Team ID, then installs
`/Applications/CuaDriver.app`, a `~/.local/bin/cua-driver` symlink, and agent
skill links where those agent directories exist. It may add `~/.local/bin` to
your shell rc file; pass `--no-modify-path` to prevent that, or `--bin-dir` to
choose another directory. Run without arguments in an interactive shell and it
offers to download the latest release. `--skip-verify` exists but is not
recommended.
