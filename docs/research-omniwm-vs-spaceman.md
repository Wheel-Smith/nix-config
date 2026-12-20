# Research: OmniWM vs Spaceman (2026-12-20)

Question: keep OmniWM as the tiling window manager on beast and work, or switch to
Spaceman (`anomalyco/spaceman`)?

Sources were read at OmniWM `main` 67f3493 (tag v0.9.5) and Spaceman `main` c6cc0ed
(latest tag v0.3.11). Citations below use `repo:path`. "Unverified" means I found no
primary source for the claim, or it rests on a docs statement I did not trace into code.

## TL;DR recommendation

**Stay on OmniWM.** Spaceman is a real tiling WM (Dwindle and Columns layouts, A–Z
named workspaces, a CLI). But it has no Niri-style scrolling layout, no tabbed
columns, no preselect, and no per-split toggle or swap, and you use all of those. It
is also 4.5 months old, calls itself an "experimental public preview", has 73 open
issues, and is not in nixpkgs. One open bug matters to you directly: the Claude
desktop app's window is never managed (#897), and that app is routed to your C
workspace.

What Spaceman does better for you: it needs only Accessibility (no Input
Monitoring), letter workspaces and "workspace to the other display" are built in (so
skhd and its jq script could go), and config is partial-by-default.

The bigger finding is about OmniWM itself. You are on 0.7.5, and 0.9.0 moved config
from TOML to **Luau with documented partial-config support**. Upgrading (rewrite the
module to emit `settings.luau`) removes most of the vendored-defaults upkeep that
bothers you today. Do that rather than switching.

## What each is

| | OmniWM | Spaceman |
| --- | --- | --- |
| What | Tiling WM: Niri-style scrolling plus Hyprland-style Dwindle BSP, with a lot of extra shell (bar, palette, Quake terminal, widgets) | Tiling WM "built around stable logical windows" (native tab switches keep their tile slot); Dwindle or Columns |
| Language / license | Swift, GPL-2.0-only | Rust, MIT |
| First commit / age | Repo created 2025-10-20 (~14 months) | Repo created 2026-08-05 (~4.5 months); first preview 0.1.0 on 2026-08-05 |
| Latest stable | v0.9.5 (2026-12-13); v0.9.0 12-04, v0.8.0 11-07, v0.7.6 10-08; nightly canaries | v0.3.11 (2026-12-07, per changelog); 19 tags, only 2 GitHub Releases (builds ship from anoma.ly) |
| Stars / forks | ~3,970 / 213 | ~1,010 / 52 |
| Contributors | BarutSRB 1,857 commits, then a long tail (hezhizhen 301, dappermint 258, ...); 0.9.0 alone merged "151 PRs from 27 contributors" | kitlangton 328 and `opencodejr[bot]` 192, others at 1–3 commits each. "We don't take pull requests ... our agents usually turn it around fast" |
| Open issues | 3 (of ~1,600 filed; triaged aggressively) | 73, mostly feature requests, several real bugs (see Risks) |
| Self-described status | Stable releases, "pins a strict supported macOS baseline" | "Experimental public preview rather than a broadly qualified release" |
| macOS floor | macOS 26+ on Apple silicon | macOS 14+ on Apple silicon |

Sources: `gh repo view` for both repos; `gh api .../releases`, `.../contributors`;
`OmniWM:README.md` (Requirements, License); `spaceman:README.md`;
`spaceman:docs/limitations.md`; `spaceman:changelog/0.1.0.md`, `0.3.11.md`;
`OmniWM` v0.9.0 release notes.

Spaceman is a window manager, not the unrelated menu-bar Spaces utility of the same
name. Its README warns that bare `brew install --cask spaceman` installs that other app
(`spaceman:README.md` › Install).

## Feature parity table

Covers everything the current config relies on (`modules/home/omniwm/default.nix`,
`modules/darwin/skhd.nix`, `modules/shared/letter-workspaces.nix`).

| Feature you use | OmniWM | Spaceman | Source |
| --- | --- | --- | --- |
| Dwindle/BSP default | Yes (`defaultLayoutType = "dwindle"`) | Yes (`layout = "dwindle"`, the default) | current config; `spaceman:docs/configuration.md` › New-Window Layout |
| Toggle to Niri scrolling columns | Yes (`toggleWorkspaceLayout`) | **No.** `columns` means equal siblings in one split, not a scrolling strip. Layout is a global setting, not per workspace | `spaceman:docs/configuration.md` › New-Window Layout |
| Tabbed columns | Yes (`toggleColumnTabbed`, tab rails) | **No.** Closest is workspace-wide "Fullscreen Layout", a monocle stack | `spaceman:docs/controls.md` L67–77 |
| Float toggle | Yes | Yes (`⌥⇧Space`) | `spaceman:README.md` Quickstart |
| Layout fullscreen (not native) | Yes (`toggleFullscreen`, per window) | Workspace-wide Fullscreen Layout only. Per-window fullscreen is open request #911 | `spaceman:docs/controls.md`; issue #911 |
| Resize grow/shrink | Yes | Yes (`⌥-`/`⌥=`, 50 pt), plus `resize width/height N` and `balance` | `spaceman:docs/controls.md` CLI table |
| Preselect split direction | Yes (`preselect.*`) | **No** command | `spaceman:docs/configuration.md` › Shortcuts (command list) |
| toggleSplit / swapSplit on focused tile | Yes | **Partial.** `layout` flips the *root* split axis only. Swaps happen via `move-direction` or drag | `spaceman:docs/controls.md` L245 |
| ⌥hjkl focus/move crossing monitors | Yes (`crossesMonitorAtEdge`, `moveCrossesMonitorAtEdge`) | Yes (built in; move "swaps or nests" and crosses displays) | `spaceman:docs/controls.md` L18–19, L94 |
| Move window to monitor (4 directions) | Yes (`moveWindowToMonitor.*`) | No dedicated command. Edge-crossing `move-direction`, drag, or `move <ws>` to a workspace on the other display | `spaceman:docs/controls.md` CLI table |
| Move workspace to other monitor | Via your skhd + jq script (`omniwmctl workspace move-to-monitor --force`) | **Built in** (`⌥⇧Tab`, `ctl move-workspace [next\|prev\|DISPLAY]`) | `modules/darwin/skhd.nix`; `spaceman:docs/controls.md` L60 |
| Workspace back-and-forth | Yes (`⌥Tab`) | Yes (`⌥Tab`) | `spaceman:README.md` |
| Workspaces 1–9 + letters C D S M R T | 1–9 native, letters through skhd → `omniwmctl` (0.7.4+ can bind 10+ itself) | **Native** `⌥<letter>` / `⌥⇧<letter>` for any letter referenced in config. New letters need an app restart | `spaceman:docs/configuration.md` › Display Assignments |
| Per-app workspace rules by bundle ID | Yes (`appRules.assignToWorkspace`) | Yes (`action = "route"`). Routes only the *first* window unless `windows = "all"` | `spaceman:docs/configuration.md` › Current Schema |
| Float rules for utilities | Yes | Yes (`action = "float"`). System Settings and Calculator already float by default | same |
| Monitor ranking by name (no swap after sleep) | Yes (`monitors.ranking`) | Partial: `[[workspaces]] monitor` takes a display name or UUID. Docs say `secondary` = "first non-main display" and advise UUIDs | `spaceman:docs/limitations.md`; `docs/compatibility.md` |
| Built-in borders | Yes (colour and width configurable) | Lab only (`[labs] focus_border`, "subtle highlight ring"). No colour or width key found | `spaceman:docs/configuration.md` › Labs |
| Focus follows mouse | Yes | Lab only (`[labs] focus_follows_mouse`, ~150 ms rest delay, not configurable, #841) | same; issue #841 |
| Mouse to focused window | Yes | Yes (`mouse_follows_focus = "window"`) | `spaceman:docs/configuration.md` › Mouse Follows Focus |
| Workspace bar hidden until modifier | Yes (OmniShell bar, `revealModifier`) | Different: transient Workspace HUD capsule on switch (on/off, icons or layouts) | `spaceman:docs/configuration.md` › Workspace HUD |
| Workspace name in menu bar | Yes (`statusBar.showWorkspaceName`) | Yes (`menu_bar_icon = "full"`, label per display) | `spaceman:docs/configuration.md` › Menu Bar Icon |
| Animations off | Yes (`animationsEnabled`) | No setting found. Motion code exists for gestures (`src/motion.rs`) | grep of `spaceman` docs/config (unverified whether layout moves animate) |
| Drag-to-swap with modifier | Yes (`gestures.mouseMoveModifierKey`) | Plain pointer drag of a tile swaps or splits, with a landing outline. No modifier option found | `spaceman:docs/controls.md` L97–103 |
| CLI / IPC for scripting | `omniwmctl` (local socket, opt-in), plus Luau `init.luau` that can run programs | `spaceman ctl ...` over a Unix socket. Custom shortcuts cannot run external commands (#945) | `OmniWM:docs/IPC-CLI.md`; `spaceman:docs/controls.md`; issue #945 |

Score on what you use: Spaceman has no equivalent for 4 of them (Niri toggle, tabbed
columns, preselect, per-split toggle/swap), only partial support for 5 (borders, FFM,
per-window fullscreen, move-to-monitor, animations off), and does 2 better (native
letter workspaces, workspace to other display).

## Nix integration

**OmniWM**
- In nixpkgs at 0.9.5 (`NixOS/nixpkgs:pkgs/by-name/om/omniwm/package.nix`), with a
  Home Manager module `programs.omniwm` (`nix-community/home-manager:modules/programs/omniwm.nix`).
- **That module still writes `settings.toml`.** Since 0.9.0 OmniWM reads
  `settings.luau`, and converts `settings.toml` only when no `.luau` file exists yet.
  The release notes say: "with Home Manager, leave `programs.omniwm.settings` unset
  and source `settings.luau` directly" (v0.9.0 notes, Breaking changes). Your module
  would need to write `xdg.configFile."omniwm/settings.luau"` itself.
- Partial config is now documented. "Omitted settings use their defaults", but "a list
  you supply, such as `workspaces`, is the whole saved list". A supplied `hotkeys` list
  leaves omitted *global* actions unassigned. An unknown key or a retired hotkey ID
  still rejects the whole file (`OmniWM:website/src/content/docs/config/settings-reference.md`
  › intro and `## hotkeys`; `config/configuration.md` › Live reload). So the
  `defaults-<version>.toml` capture step goes away. You would still list every hotkey
  you want, re-add any upstream `appRules` worth keeping, and watch for keys removed
  upstream (0.9.5 removed `general.language`). Partial-merge behaviour is taken from
  the docs, not traced in source.
- Settings written from the GUI follow symlinks. A read-only target makes GUI edits
  fail, and the Nix file stays authoritative (`config/configuration.md` › Live reload).

**Spaceman**
- **Not in nixpkgs, nor in home-manager or nix-darwin** (gh code search for "spaceman"
  in those repos found only unrelated hits). Ways to install: the Homebrew cask
  `anomaly-spaceman` (in `Homebrew/homebrew-cask:Casks/a/anomaly-spaceman.rb`) through
  nix-darwin's `homebrew.casks`, or a hand-written derivation around the notarized zip.
- Config: `~/Library/Application Support/Spaceman/config.toml` (or `SPACEMAN_CONFIG`),
  TOML, `version = 1`. Missing keys take defaults. Unknown fields are rejected. A bad
  file at startup falls back to defaults, and a bad live edit keeps the last valid
  config (`spaceman:docs/configuration.md` › Current Schema). That shape is easy to
  generate from Nix with `pkgs.formats.toml`.
- Settings and CLI edits follow symlinks (`spaceman:src/config/write.rs`), so a
  store-backed file would make GUI edits fail rather than clobber it. I did not test
  this.
- Release builds update themselves from `anoma.ly`. `SPACEMAN_DISABLE_UPDATES=1`
  turns that off "per launch" (`spaceman:docs/security-and-privacy.md`). It is
  unverified how to set that for the `SMAppService` login item, so a Nix-pinned
  version and the in-app updater could fight.

## Work-Mac constraints

| Constraint | OmniWM | Spaceman |
| --- | --- | --- |
| SIP must stay on | Yes, "official releases do not require disabling SIP" (`help/known-limitations.md`) | Yes, "Disabling System Integrity Protection is never required" (`docs/security-and-privacy.md`) |
| Scripting addition / Dock injection | None documented | None |
| Private APIs | "Selected private Apple APIs". Pins a strict supported macOS baseline | `_AXUIElementGetWindow` and SkyLight focus/hotkey symbols, with public fallback (`docs/security-and-privacy.md` › Native Interfaces) |
| TCC grants needed | Accessibility **and Input Monitoring**. Screen Recording and Full Disk Access optional | **Accessibility only.** Screen Recording "never requested". No Input Monitoring check found in `src/` (grep) |
| Network | Daily update check (you disable it); OmniShell widgets can call hosts. MDM can force `com.barut.OmniWM` keys to block shell network or providers (`config/managed-preferences.md`) | No telemetry. Release builds poll `anoma.ly` for updates |
| Notarized | Yes (Developer ID) | Yes (Developer ID, team `5NZ4Q7NXJ4`) |

On grants dropped at version bumps: Spaceman needs one TCC grant instead of two, so
there is less to re-grant. It is unverified whether either app keeps its grant across
updates. Your current drops may come from the Nix store path changing, which would hit
any Nix-packaged app. Spaceman's docs note that macOS 27.3 renamed the Accessibility
list to "System & App Protection Override" (`docs/compatibility.md`).

## Risks / open issues

**Spaceman**
- #897 (open): the Claude desktop app (`com.anthropic.claudefordesktop`) main window
  is never observed (not tiled, floated, or movable), and a `tile` rule cannot help.
  You route this app to workspace C.
- #727 (open): Mission Control thumbnails become tiny. The docs' workaround is "Group
  windows by application" (`docs/limitations.md`).
- #968 (open): a parked window that disappears while its app runs is retried forever
  and blocks quit.
- #986 (open): switching breaks on another keyboard layout. Your system locale is
  Estonian (see the bicep note in `overlays/default.nix`). It is unverified whether
  you type with a non-US layout.
- Off-screen "parking" model: hidden-workspace windows sit past a display corner, and
  you must not delete `parked-windows.json` (`README.md` › Recover or Uninstall).
- Plain-Option shortcuts pause while any app holds Secure Input. `ctrl+alt` avoids
  this (`docs/configuration.md` › Shortcuts).
- No external PRs; development is largely agent-driven (contributors list). Fast fixes,
  but a single-vendor bus factor.
- Little Snitch: both tools depend on the Accessibility API. Spaceman ignores "apps with
  incomplete Accessibility support" (`docs/compatibility.md`), so expect the same
  behaviour as today (unverified).

**OmniWM**
- Fast-moving with breaking changes in every minor release: 0.8.0 replaced the
  workspace bar with OmniShell, 0.9.0 moved settings to Luau, 0.9.5 removed
  `general.language` and renamed `center-column`. Pinning stays necessary.
- The scope keeps growing (widgets, community packages, programs that run "with your
  full user rights"). None of it is needed for tiling, but it adds surface area. MDM
  managed preferences can restrict it.
- Only 3 issues are open, so the tracker gives little view of current bugs. Release
  notes and closed issues are the better signal.
- 0.8.0 turned the bar into a 32 pt full-width bar by default. Your
  `workspaceBar.revealModifier` setup needs rechecking after an upgrade (v0.8.0 notes,
  Breaking changes).

## Migration cost

**OmniWM 0.7.5 → 0.9.x (recommended path):** medium, one-off.
1. Rewrite `modules/home/omniwm/default.nix` to emit `settings.luau` (a Nix-to-Luau
   table serializer, or `lib.generators.toLua`) with only your overrides, the full
   hotkey list you want, workspaces, appRules and monitor ranking. Delete
   `defaults-*.toml`, the `just omniwm-capture` step and the key-checking code (or
   keep a light check against `omniwm-config.d.luau`).
2. Bump the overlay (or drop it, since nixpkgs is at 0.9.5, though keeping a pin is
   wise).
3. Recheck the bar (OmniShell) and the Hidden Bar interaction. Re-grant TCC.
4. Optional: drop skhd. 0.7.4+ binds workspaces 10+ natively
   (`letter-workspaces.nix` comment), and `init.luau` can script the
   other-monitor toggle.

**OmniWM → Spaceman:** medium to high, and it loses features.
- Write a new `config.toml` generator, roughly 80 lines (simpler schema, partial OK).
  Package Spaceman via cask or a derivation, and handle the self-updater.
- Drop skhd and the jq toggle. Spaceman covers letters and the other-display move.
- Give up the Niri toggle, tabbed columns, preselect, per-split toggle/swap, coloured
  borders and per-window fullscreen. Accept Lab-only FFM and borders.
- Rollback stays cheap: AeroSpace is still kept commented out (`docs/rollback.md`).

## Recommendation

Keep OmniWM and plan the 0.9.x upgrade with a Luau-based module. It keeps every
behaviour you rely on and removes the main maintenance cost you have today. Spaceman
is a credible, well-documented newcomer with a cleaner permission story. Today it is a
narrower Dwindle-only tiler in preview, with a live bug against an app you route.

Conditions that would change this:
- You stop using Niri scrolling, tabbed columns and preselect, and Dwindle plus a
  monocle is enough. Spaceman then becomes reasonable, especially on work, where one
  TCC grant beats two.
- Work's MDM blocks or keeps revoking **Input Monitoring** while allowing
  Accessibility. Spaceman is the option that needs only Accessibility.
- The work Mac cannot run macOS 26+. OmniWM requires it; Spaceman runs on 14+.
- OmniWM's growing scope (OmniShell or community packages) becomes a security or
  stability problem on the managed Mac.
- Spaceman fixes #897, ships a scrolling or tabbed layout, and lands in nixpkgs. Then
  re-evaluate (around v0.5 or later).

## Sources

- OmniWM repo, `main` 67f3493: `README.md` (Highlights, Requirements, Installation);
  `website/src/content/docs/config/configuration.md`, `config/settings-reference.md`,
  `config/managed-preferences.md`, `help/known-limitations.md`; `docs/IPC-CLI.md`.
- OmniWM releases: https://github.com/OmniNull/OmniWM/releases/tag/v0.8.0,
  https://github.com/OmniNull/OmniWM/releases/tag/v0.9.0,
  https://github.com/OmniNull/OmniWM/releases/tag/v0.9.5
- OmniWM issues: https://github.com/OmniNull/OmniWM/issues (3 open on 2026-12-20)
- Spaceman repo, `main` c6cc0ed: `README.md`, `docs/configuration.md`,
  `docs/controls.md`, `docs/compatibility.md`, `docs/limitations.md`,
  `docs/security-and-privacy.md`, `config.example.toml`, `changelog/0.1.0.md`,
  `changelog/0.3.9.md`–`0.3.11.md`, `src/config/write.rs`, `src/motion.rs`.
- Spaceman issues: https://github.com/anomalyco/spaceman/issues/897, /727, /968, /986,
  /945, /911, /841 (73 open on 2026-12-20)
- nixpkgs: https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/om/omniwm/package.nix
- Home Manager: https://github.com/nix-community/home-manager/blob/master/modules/programs/omniwm.nix
- Homebrew cask: https://github.com/Homebrew/homebrew-cask/blob/master/Casks/a/anomaly-spaceman.rb
- This repo: `modules/home/omniwm/default.nix`, `modules/darwin/skhd.nix`,
  `modules/shared/letter-workspaces.nix`, `overlays/default.nix`, `docs/rollback.md`,
  `docs/work-mac.md`.
