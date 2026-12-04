# Mod Menu 0.8.2

Client-side Roblox mod menu generated from the supplied source files.

## Files

- `src/` - modular development source.
- `dist/ModMenu.lua` - runnable single-file bundle for an executor.
- `build.py` - concatenates `src/*.lua` into the bundle (`python build.py [version]`).
- `loader.lua` - fetches and runs each module from this repository.
- `tests/` - offline Luau tests (`python tests/run_tests.py --luau <path>`).
- `docs/` - usage notes; `docs/DEX.md` covers the 0.8.2 explorer and its local
  Dex++ reference/provenance.

## Usage

1. Open your executor.
2. Inject into a Roblox client.
3. Execute `dist/ModMenu.lua` (or `loader.lua`).
4. Press the configured open key (default `RightShift`) to show/hide the menu.
5. Press `Ctrl+K` or click the `>_` button in the title bar for commands.
6. Use the `Settings` tab to change the open key, manage commands and save settings.

## Commands and keybinds

The palette is plain-command based: `help`, `cmds`, `fly on`, `speed 50`, etc.
A leading `/` or `>` is ignored. The `;` prefix still belongs to the optional
Reviz/ShatterVast payloads, so keep using `;cmds` there - the menu palette does
not touch it.

- `Enter` runs, `Tab` completes the highlighted suggestion, `Esc` closes.
- `Up`/`Down` selects a suggestion, `Ctrl+Up`/`Ctrl+Down` walks history.
- Quotes group arguments (`tp "Some Player"`); `&&` chains commands
  (`speed 50 && jump 80`). Every segment runs and failures are reported.
- Commands only match registry entries; user input is never passed to
  `loadstring`/`load`/`require`.

Examples:

```text
cmds
help tp
fly on && speed 60
tp SomePlayer
tp 0 50 0
spawn
savepos base
savewp roof && tpwp roof
delwp roof / clearwp / waypoints
bind F fly
binds
unbind F
follow SomePlayer && unfollow
copyplayerpos SomePlayer
serverinfo / copyjobid
joinserver <jobId> / hop
antiidle
panic
version
```

`bind <key> <command>` stores one command per key in the config
(`ModMenuConfig.json`, schema 3). Keys accept `Enum.KeyCode` names or aliases
(`f`, `rshift`, `space`). The menu's open key, `Esc`, `Tab` and `Enter` are
reserved. Dispatch is skipped while a TextBox is focused, while the palette is
open, and when the game consumed the key; re-executing the menu disconnects the
old listener. The default hotkey (`Ctrl+K`) is skipped when another TextBox owns
the keyboard, and the visible `>_` button is the fallback.

## Tabs

- **Home** - About text, `Copy Position`, `Fullbright` shortcut.
- **Player** - `WalkSpeed`, `JumpPower` and `Gravity` sliders; per-PlaceId waypoint
  management (save/select/teleport/delete/clear/markers); player dropdown with
  teleport, spectate, follow/unfollow, copy position and player info.
- **Movement** - `Fly` (camera-relative WASD + Space/Shift for altitude, with a
  fly-speed slider; velocity is smoothed so it glides), `Noclip`, `Float Platform`.
- **Visual** - Player ESP (Highlight + name/health/distance labels), `Fullbright`,
  `Remove Fog`, Field of View, Clock Time.
- **World** - `Anti-Lag / Low Graphics`, `Anti-Idle`, server info / copy JobId /
  join JobId / server hop, `Rejoin`.
- **Teleport** - `Teleport to Spawn`, `Copy Position`, player/waypoint shortcuts,
  `Rejoin Server`.
- **Character** - Hip Height, `Platform Stand`, `Invisible`, `No Limbs` / `No Arms` / `No Legs`,
  `Block Hats`, View Player, Unview, Reset Movement.
- **Protection** - `Anti-Fling` and `Anti-Teleport`, plus `Player Guard` (AFK proximity
  escape; see Notes).
- **Utility** - Dex Explorer (native 0.8.2 tree/Properties/search), SakuraVibes999's Reviz Admin, Grac3Haz3Lion's ShatterVast Admin, Click Teleport, Save / Load Position, Workspace Visibility,
  Restore Workspace, Click Delete (reversible), Lock Workspace, Tool Grabber, Tool Reach,
  `Interactions` and diagnostics (`FE Check`, `Player Info`).
- **Settings** - Open Key, Hide Other GUIs, Background Image on/off and brightness,
  a Commands section (open palette / list commands / list keybinds), and
  Persistence (`Auto-Save`, `Remember Toggles on Load`, `Save Now`,
  `Reset Toggles Now`, `Wipe Saved Config`).

## Notes

- **Command palette:** a themed overlay inside the existing ScreenGui. It shows
  autocomplete rows with aliases/descriptions, keeps a scrollable output
  transcript, and stores the last 50 commands in the config for history. The
  panel sinks clicks so only the dimmed area outside closes it. Input is
  TextBox-safe: chat/executor prompts keep focus, Escape always closes, and the
  hotkey does not fire while another TextBox is focused. `Ctrl+K` is the
  documented hotkey and the `>_` title-bar button is the visible fallback;
  `;` is intentionally not used.
- **Config schema 3:** adds `waypointsByPlace` (named waypoints scoped to the
  `PlaceId`) while keeping the legacy `waypoints` mirror for the current place.
  Loading validates every field: wrong types are dropped, non-finite numbers are
  rejected, known slider ids are clamped to their UI ranges, and map/string/
  place/waypoint sizes are capped. Schema-1/2 files (including the old single
  waypoint list and `savedPosition`) load and migrate unchanged; newer files
  load known fields with a console warning. Save failures are returned and
  toasted (rate-limited) instead of silently ignored.
- **UI:** sakura-pink theme with animated switch toggles, slider thumbs +
  value labels, active-tab indicator, tweened hover/press animations,
  pop-in/out window animation, and slide-in toast notifications (stacking,
  auto-dismiss; engine notifications as fallback). The default accent is
  sakura pink; schema 3 keeps the older fields, so existing configs load
  unchanged.
- **Background image:** the menu loads `ModMenuBackground.png` (or `picture.png`) from the
  executor's workspace folder via `getcustomasset` (Real: its Workspace
  folder), auto-downloading `picture.png` into `ModMenuBackground.png` if missing.
  If `getcustomasset` is unavailable it falls back to the uploaded decal id in
  `BACKGROUND_ASSET_ID` (src/ui/menu.lua), then to a solid background.
- **Remote assets:** every remaining download (loader, Reviz / ShatterVast payloads, background
  image) uses `ModMenu.Config.repoBase` in `src/core/config.lua`. If the repository moves, change
  that single value instead of editing each feature file. Dex is self-contained since 0.8.0.
  No Roblox upload is needed on Real.
- **Dex Explorer (0.8.2):** the old remote Dex 2.x payload is no longer loaded. The native
  explorer discovers services from the reference order plus the live DataModel, lazily populates
  the tree, supports search (`/isa`, `/remotes`, `/rad`, `/class`, `/name`, ...), selection,
  expand/collapse/refresh and a filterable Properties pane. Properties uses executor
  `getproperties` when available and a curated per-class fallback otherwise; edits are type-aware
  and guarded. Lifecycle remains serialized/failure-safe and cleanup is attribute-only
  (`ModMenuDexOwned`), never a generic-name sweep. See `docs/DEX.md` for provenance and limits.
- **Background controls:** Settings > Background has an on/off toggle and a
  brightness slider (0-255, default 80). Both persist in `ModMenuConfig.json`.
  Lower = darker photo = more text contrast.
- **Layering gotcha (fixed):** ZIndex is sorted across the whole ScreenGui, so
  the photo must sit at ZIndex 0 with the root frame's background transparent;
  an opaque root paints over the photo and the menu looks black. Widgets get
  depth-based ZIndex values from `ModMenu.Menu.applyZOrder()` so children draw
  above their parents - call it after adding new widgets. Dimming uses
  `ImageColor3`, not a black overlay frame, which would darken the text too.
- **Reloads:** startup destroys any previous `ModMenu` ScreenGui (including one
  parented in a `gethui` hidden container) and disconnects the previous run's
  input listeners, so re-executing the bundle never stacks two menus.
- **Waypoints:** names are per-place, trimmed, control-character stripped and
  capped; `savewp` with an existing name updates it. `Show Waypoint Markers`
  creates temporary neon/label parts in the workspace and removes them when
  disabled or on re-execution.
- **ESP:** team check hides same-team players, max distance 0 means unlimited,
  and labels update only when their text changes. Resources are removed on
  player leave, respawn/character replacement and re-execution.
- **Players:** partial names prefer exact Name/DisplayName, then a unique
  prefix/substring. Ambiguous queries return the candidate list instead of
  guessing. Follow stops automatically when the target leaves.
- **Servers / anti-idle:** `joinserver` uses `TeleportService`; `hop` is a fresh
  same-place server chosen by Roblox (there is no public least-populated-server
  API). `antiidle` needs the executor's `VirtualUser` service and disables
  itself with a clear message if unavailable. Server anti-cheat can still
  rubber-band client teleports.
- **Protection tab:** anti-fling watches the root part each Heartbeat and, when linear velocity
  exceeds the slider (default 400 studs/s) or angular velocity exceeds 50 rad/s, zeroes the
  momentum, unseats you, and snaps you back to the last safe pose (if moved more than 5 studs).
  Anti-teleport reverts any single-frame displacement larger than its slider (default 50 studs),
  rate-limiting its notifications. Both re-baseline on respawn and pause while an internal
  bypass window is open, which Click TP, waypoints and saved positions set before moving you.
  Anti-teleport can rubber-band against legitimate server teleports - turn it off in games
  that teleport you by design.
- **Player Guard (AFK):** when no input arrives for the slider timeout (default 60 s) you are
  considered AFK and the guard watches for other players inside the detect radius (default
  30 studs). The nearest one triggers an escape teleport (default 150 studs) directly away
  from them, with a 3 s cooldown between escapes. Destinations are raycast-validated
  (mostly clear path plus walkable ground), so an escape never lands in the void; when
  nothing qualifies it falls back to the last spot where you stood on solid ground. An
  anti-void watchdog restores that spot if you start falling while AFK, and
  `Trigger: Always` keeps the escape guard running even when you are active.
  `Test: Escape Nearest Player` performs one escape on demand. Server anti-cheat can
  rubber-band client teleports, same as other teleports.
- **Utility > Interactions:** the auto loops fire every ClickDetector (`fireclickdetector`)
  and every other part with a TouchTransmitter (`firetouchinterest` begin+end pair from your
  root part) in the workspace once per interval (slider, default 1s). Your own character is
  skipped. If the executor lacks either global, the toggle switches itself back off with a
  notification.
- **Persistence:** `Remember Toggles on Load` defaults **off**, so every run - including a
  server hop - starts with all feature toggles off; only non-feature settings (open key,
  accent, background, waypoints, saved position) persist. Off is non-destructive: saved
  toggle values stay in the file and are merged back on the next save unless you explicitly
  change that feature in the current session. Turn it on to restore active features across
  runs. `Auto-Save` (default on) writes `ModMenuConfig.json` on every change; turn it off to
  persist only when you press `Save Now`. `Reset Toggles Now` switches every feature off
  immediately, and `Wipe Saved Config` restores movement/gravity/FOV/lighting/workspace/
  camera, stops features, deletes the file and resets in-memory state and widgets.
- **SakuraVibes999's Reviz Admin:** Utilities > `SakuraVibes999's Reviz Admin` fetches `reviz.lua` from the repo and runs it
  through `loadstring`, loading the revived Reviz command bar (prefix `;`). Turning it off
  calls the script's `RevizAdminUnload` hook. Press `;` to focus the bar, or `;cmds` for the
  command list. Requires network access and `reviz.lua` at the repo root.
- **Grac3Haz3Lion's ShatterVast Admin:** Utilities > `Grac3Haz3Lion's ShatterVast Admin` is a separate, optional admin script
  (independent from Reviz). It fetches `shattervast.lua` from the repo and runs the improved
  ShatterVast command bar (prefix `;`). Turning it off calls the script's `ShatterVastUnload`
  hook; re-enabling cleans up the previous run first, so bars never stack. Press `;` to focus
  the bar, or `;cmds` for the command list. Both ShatterVast and Reviz use the `;` prefix, so
  enable only one at a time.
- Effects are client-local unless the game deliberately exposes server behavior.
- Server-authoritative values cannot be permanently changed from the client.

## What's new in 0.8.2

Live Dex startup hotfix; all 96 commands are preserved.

- **Root cause:** `ModMenu.Theme.stroke` was defined as a Color3 in the theme
  table and then overwritten by the `stroke()` helper function. Dex passed that
  function as the colour for `UIStroke.Color`/`TextColor3`, producing
  `Unable to assign property Color. Color3 expected, got function`.
- **Fix:** the colour is now `ModMenu.Theme.strokeColor`; the `Theme.stroke`
  helper name is unchanged for the rest of the UI. All Dex colour references use
  `strokeColor`.
- **Coverage:** the bundle mock now enforces GUI property types (Color3,
  string/boolean/number/EnumItem, Vector2/UDim2/UDim/CFrame/Vector3). Tests
  reject functions assigned to Color3 fields and assert the helper/colour split.
- **Tests:** 129 focused checks + 96-command smoke + Luau compile. Version
  0.8.2 everywhere.

## What's new in 0.8.1

Dex correctness/hardening release; all 96 commands are preserved.

- **Refresh isolation:** descendant handlers ignore the Dex and Sakura menu
  GUIs, cannot be triggered by their own render, and only invalidate the nearest
  cached branch. Collapsed branches are refreshed lazily when opened.
- **Live enums:** real `EnumItem.EnumType` objects resolve via protected
  indexing/`GetEnumItems()`, with case-insensitive and qualified-name edits.
- **Full-fidelity editing:** a separate `EditText` carries Color3 hex,
  full-precision vector/UDim components, raw long/escaped strings and CFrame
  position; display `ValueText` stays compact. Parsing accepts both forms and
  CFrame position edits keep rotation.
- **Selection/focus/scroll:** selection survives refresh by Instance identity;
  focused editors are not destroyed by auto refresh; Properties scroll position
  is preserved for same-instance renders/filters.
- **Honest editability:** writable fields such as `ImageLabel.Image`,
  `Sound.SoundId`, `WorldPivot` and assembly velocities are editable; genuinely
  protected or unsupported types are read-only with a reason. BrickColor,
  NumberRange and Rect editors added.
- **Search/scale:** `/rad` caches the root once and rejects invalid/negative
  radii; `/isa` is case-insensitive across base classes; whitespace is the all
  filter; every documented mode is tested. Tree rendering is capped at 500 rows
  with an explicit truncation status.
- **Properties/getproperties:** maps, lists and empty results are handled,
  functions/signals are skipped, and curated fields are always merged. Shared
  pcall-guarded setProperty path; weak-key tree caches.
- **`Dex.isOpen`:** malformed handles no longer throw and Root/ancestor fallback
  is used.
- **Tests:** 127 focused checks + 96-command smoke + Luau compile. Version
  0.8.1 everywhere.

## What's new in 0.8.0

- **Native Dex Explorer:** removed the runtime Dex 2.x payload. `dex_core.lua`
  discovers the full live service set (including later services), lazily builds
  the tree and provides `/isa`, `/remotes`, `/bindables`, `/scripts`, `/services`,
  `/players`, `/rad`, `/class` and `/name` search with a traversal cap.
  `dex_ui.lua` adds selection, expand/collapse, refresh, "Search workspace",
  filterable Properties, category headers, attributes and typed guarded editing.
- **Properties:** executor `getproperties` when available; otherwise a curated
  per-class fallback. The old blank pane came from the payload's runtime API/RMD
  downloads. Unsafe fields (`ClassName`, `Parent`, absolute/identity/source/asset
  fields) are refused; writes are pcall-guarded.
- **Lifecycle:** serialized generation-guarded mounts, failure toggle sync,
  debounced live descendant refresh, reopen without stacking, and attribute-only
  cleanup (`ModMenuDexOwned`). Foreign generic GUI names are never swept.
- **Reference:** local `dex++/out.lua` (Dex++ 3.0 by Chillz) inspected read-only
  for layout/interaction; not executed, fetched or redistributed. See
  `docs/DEX.md`.
- Tests: new Dex model suite plus rewritten bundle lifecycle tests; full suite
  115 focused checks + 96-command smoke + compile. Version 0.8.0 everywhere.

## What's new in 0.7.1

Correctness/hardening release; all 96 commands and their public behaviour are
preserved.

- **Payload GUI ownership:** Dex / Reviz / ShatterVast no longer recursively
  delete by generic names. They snapshot their candidate containers, adopt only
  GUIs created under their own holder, tag them with a `ModMenu*Owned`
  attribute, and adopt that tag on later runs. Foreign `MainMenu`, `Intro`,
  `Window`, `Context`, `CommandBar`, `Notification` and `InfoGUIv2` GUIs
  survive. Loads are serialized/generation-guarded; failed loads clear the
  toggle and sync the widget.
- **Wipe/Panic/reset:** restore movement, gravity, FOV, lighting, workspace
  transparency/anchoring and the follow/view camera; sync state + all widgets;
  clear touched flags. Palette `wipe` records history before executing, so it no
  longer recreates the deleted config file.
- **Workspace Visibility restore** resets state, `touched` and the slider.
- **Fly/Float** enable/cleanup are idempotent and remove duplicate movers.
- **PlatformStand** is snapshot-once and nil-safe across respawn; **FOV**
  re-applies on respawn / camera swap when touched.
- **openKey** uses one synchronized source for settings, strings and widget;
  **View/Unview/Panic/Wipe** stop follow, and a failed follow preserves the old
  camera state.
- **Loader** errors are module-aware; core failures abort cleanly with a useful
  warning, optional module failures continue. Player Guard resets its grounded
  spot/cooldown on root changes; PlayerRemoving refresh is deferred.
- **World tools** skip Terrain, guard per-part operations, and click-delete
  restores each part safely. Keybind collisions resolve deterministically;
  waypoint caps prioritize the current place; compat file wrappers no longer
  nest; the background fetch is asynchronous.
- Tests: 101 offline checks (new bundle-level feature/payload suites plus core
  regressions), 96-command smoke test, and compile checks. Version bumped to
  0.7.1 everywhere.

## What's new in 0.7.0

- **Named per-PlaceId waypoints** with save/goto/list/delete/clear, UI
  management, optional markers, caps, validation, `Protection.bypass` teleports
  and legacy migration. `savepos`/`loadpos` remain compatible.
- **ESP upgrade**: Highlight + BillboardGui labels, team check, max distance,
  fill/outline settings, 4 Hz throttled scans and correct cleanup on leave,
  respawn and re-execution.
- **Player utilities**: ambiguity-aware partial names, teleport-to-player,
  spectate/view, follow/unfollow with cleanup, copy position/info, player list.
- **QoL/server**: VirtualUser anti-idle, JobId/server info and copy, join a
  JobId, and a clearly labeled server hop. No fake server-side capabilities.
- **Reliability**: `gethui` duplicate-window cleanup, stale-camera avoidance,
  re-execution restoration of FOV/gravity/ClockTime/slider snapshots,
  `rejoinQueued` reset, shared wipe widget/dropdown sync, cached interaction
  scans.
- **Config schema 3** with per-place waypoints and migrations; tests cover
  waypoint/player logic and the 96-command bundle; version bumped to 0.7.0
  (superseded by 0.7.1). See the root `README.md` for the full list.

## What's new in 0.6.0

- Actions state hub, command registry/parser (`&&`, quotes, typed args, history,
  aliases), themed command palette (`Ctrl+K` + `>_` button), full command set
  with Infinite Yield aliases, persistent keybinds, and schema-2 validated
  config. See the root `README.md` for the full list.
- `build.py` wraps modules in blocks to respect Luau's register limit; `tests/`
  covers parser/registry/config/actions/keybinds offline.

## Credits

- Service / capability / config approach adapted from Infinite Yield.
- Window / container approach adapted from TopKek.
