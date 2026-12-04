# Mod Menu 0.8.2

Client-side Roblox mod menu generated from the supplied source files.

## Files

- `src/` - modular development source.
- `dist/ModMenu.lua` - runnable single-file bundle for an executor.
- `build.py` - rebuilds the bundle from `src/*.lua` (`python build.py [version]`).
- `loader.lua` - fetches and runs each module from this repository.
- `tests/` - offline Luau tests for the command/config/actions/keybind core (see `tests/README.md`).
- `docs/` - usage notes; `docs/DEX.md` documents the 0.8.2 explorer and the
  local Dex++ reference/provenance.

## Usage

1. Open your executor.
2. Inject into a Roblox client.
3. Execute `dist/ModMenu.lua`.
4. Press the configured open key (default `RightShift`) to show/hide the menu.
5. Press `Ctrl+K` (or click the `>_` button in the title bar) for the command palette.
6. Use the `Settings` tab to change the open key, manage commands and save settings.

## Commands

The palette accepts plain commands - no prefix is required (a leading `/` or
`>` is tolerated). It is deliberately **not** the `;` prefix used by the
optional Reviz/ShatterVast payloads, so those can stay enabled without fighting
the palette.

Key bindings inside the palette:

- `Enter` run the typed command, `Tab` complete the highlighted suggestion.
- `Up`/`Down` move through suggestions, `Ctrl+Up`/`Ctrl+Down` walk history.
- `Esc` close; `Ctrl+K` toggles the palette. A `>_` button in the title bar
  does the same thing.
- Quotes group arguments (`tp "Some Player"`), `&&` chains commands
  (`speed 50 && jump 80`), and every segment runs even if one fails.
- Commands never evaluate Lua. User text is only tokenized and matched against
  the registry; there is no `loadstring`/`load` path.

Useful examples:

```text
cmds                          -- every command, grouped
help fly                      -- usage + description
fly on                        -- toggle a feature (on/off/true/false/1/0)
speed 50 && jump 80           -- set sliders
tp SomePlayer                 -- teleport to a player (alias: goto)
tp 0 50 0                     -- teleport to explicit coordinates (alias: tppos)
spawn                         -- teleport to the nearest SpawnLocation
savepos base                  -- save a position, loadpos to return
savewp roof && tpwp roof      -- named per-PlaceId waypoints (index also works)
delwp roof / clearwp          -- delete one / clear this place
waypoints                     -- list this place's waypoints
bind F fly                    -- persistent keybind (see below)
binds / unbind F              -- list / remove keybinds
openkey F2                    -- change the menu open key
guardmode Always              -- Player Guard trigger
follow SomePlayer             -- lock camera to a player
unfollow                      -- restore your own camera
copyplayerpos SomePlayer      -- copy another player's position
serverinfo / copyjobid        -- PlaceId/JobId/player count
joinserver <jobId>            -- join a specific server (TeleportService)
hop                           -- ask Roblox for a fresh server
antiidle                      -- VirtualUser anti-idle toggle
panic                         -- all features off, movement + workspace restored
version                       -- menu version
```

Infinite Yield style aliases are registered where they make sense: `ws`
(walkspeed), `jp` (jumppower), `fb` (fullbright), `invis`, `goto`, `rejoin`,
`dex`, `grab`, `fe`, `plrs`, and more. `help <name>` always prints the alias
list.

Keybinds are one key per command, persisted in the config
(`State.keybinds`). `bind` validates the key and command, rejects keys the menu
owns (`Esc`, `Tab`, `Enter`, the menu open key) and warns when the same command
is already bound elsewhere. Keybinds are ignored while any TextBox is focused,
while the palette is open, and when the game consumed the input
(`gameProcessed`). Re-executing the menu disconnects the previous listener.

## Features

The menu is organised into tabs. What each one currently does:

- **Home** - About text, `Copy Position`, `Fullbright` shortcut.
- **Player** - `WalkSpeed`, `JumpPower` and `Gravity` sliders; per-PlaceId waypoint
  management (save, select, teleport, delete, clear, optional 3D markers); and a
  player dropdown with teleport, spectate, follow/unfollow, copy position and
  player info.
- **Movement** - `Fly` (camera-relative WASD + Space/Shift for altitude, with a
  fly-speed slider; velocity is smoothed so it glides), `Noclip`, `Float Platform`.
- **Visual** - Player ESP (Highlight + configurable BillboardGui name/health/
  distance labels, team check, max distance, fill transparency and outline),
  `Fullbright`, `Remove Fog`, Field of View, Clock Time.
- **World** - `Anti-Lag / Low Graphics`, `Anti-Idle` (VirtualUser), server info
  (`JobId`, `PlaceId`, player count), `Copy JobId`, `Join JobId`, `Server Hop`,
  `Rejoin`.
- **Teleport** - `Teleport to Spawn`, `Copy Position`, player/waypoint shortcuts,
  `Rejoin Server`.
- **Character** - Hip Height, `Platform Stand`, `Invisible`, `No Limbs` / `No Arms` / `No Legs`
  (hidden with transparency rather than unparenting, so the rig stays intact),
  `Block Hats`, View Player, Unview, Reset Movement. Character toggles re-apply
  automatically after you respawn.
- **Protection** - `Anti-Fling` (watchdog that zeroes runaway velocity, unseats fling
  seats and snaps you back to your last safe position), `Anti-Teleport` (reverts
  single-frame moves larger than the slider) and `Player Guard` (while AFK, escapes away
  from any player that comes near - see Notes). The menu's own teleports are exempted
  through an internal bypass window.
- **Utility** - Dex Explorer (native 0.8.2 tree/Properties/search, no remote payload), SakuraVibes999's Reviz Admin, Grac3Haz3Lion's ShatterVast Admin, Click Teleport, Save / Load Position, Workspace Visibility,
  Restore Workspace, Click Delete (reversible), Lock Workspace, Tool Grabber, Tool Reach,
  plus `Interactions` (`Auto Click Detectors` and `Auto Touch Parts`) and diagnostics
  (`FE Check`, `Player Info`).
- **Settings** - Open Key, Hide Other GUIs, Background Image on/off and brightness,
  a Commands section (open palette / list commands / list keybinds), and
  Persistence: `Auto-Save`, `Remember Toggles on Load`, `Save Now`,
  `Reset Toggles Now`, `Wipe Saved Config`.

## Notes

- **Command palette:** `Ctrl+K` or the `>_` title-bar button opens a themed
  overlay in the existing ScreenGui. Suggestions show aliases and descriptions,
  the transcript keeps the last ~160 lines, and history persists in the config.
  Input is TextBox-safe: the hotkey and keybinds are ignored while chat/executor
  prompts have focus, Escape always closes, and clicks on the panel do not fall
  through to the outside-click dimmer. `;` remains reserved for the optional
  Reviz/ShatterVast command bars - the palette uses plain commands and `&&`.
- **Config schema:** `ModMenuConfig.json` now carries `schema = 3` plus
  `keybinds`, `commandHistory` and `waypointsByPlace` (plus a legacy `waypoints`
  mirror for the current place). Loading validates types, rejects non-finite
  numbers, clamps known slider ids to their UI ranges and caps map/place/
  waypoint sizes; older schema-1/2 files (including the old single waypoint
  list and `savedPosition`) load and migrate unchanged, and newer files keep
  the fields this build understands. `Config.save()` returns `(ok, error)` and
  reports write failures through a toast (rate-limited) instead of silently
  losing settings.
- **Client-side limits:** every feature is local to your client. Server-
  authoritative values (currency, health, server-side positions) cannot be
  permanently changed, and anti-cheat can rubber-band client teleports.
  Config/keybind writes require an executor that exposes `writefile`.
  Reviz/ShatterVast still load their own remote payloads through the executor.
  Dex is self-contained since 0.8.0 and does not download code or the Roblox API
  dump; that is separate from the command parser, which only matches registered
  commands and never evaluates input.
- **UI:** the menu uses a sakura-pink theme with animated switch toggles,
  slider thumbs with value labels, an animated active-tab indicator, tweened
  hover/press feedback, open/close scale animation, and in-game notifications
  rendered as slide-in toasts (newest on top, stacking, auto-dismiss; the
  engine notification is the fallback if the toast UI cannot be created). The
  default accent is now sakura pink - a saved config keeps whatever accent it
  already stored. Schema 3 keeps the schema-1/2 fields, so older files load
  unchanged.
- Effects are client-local unless the game deliberately exposes server behavior.
- Server-authoritative values cannot be permanently changed from the client.
- **Waypoints (0.7.0):** waypoints are named and scoped per `PlaceId`, so a
  server hop never mixes two maps. `savewp <name>` updates an existing name
  instead of duplicating it; `tpwp` accepts a name or index; `delwp`, `clearwp`
  and the Player tab manage the list. `savedPosition` / `savepos` / `loadpos`
  still work as the older single-slot shortcut. Names are trimmed, stripped of
  control characters and capped at 64 chars; each place and the whole map are
  capped. `Show Waypoint Markers` creates non-colliding neon parts with labels
  in the workspace and removes them when switched off or on re-execution.
- **Player ESP (0.7.0):** uses one Highlight plus a BillboardGui per visible
  player. Configurable team check, max distance (0 = unlimited), fill
  transparency, outline, and name/health/distance labels. Updates are throttled
  to 4 scans/second; text is only rewritten when its value changes. Resources
  are cleaned up on toggle-off, `PlayerRemoving`, character replacement/respawn
  and re-execution.
- **Player utilities (0.7.0):** `view`/`spectate`, `follow`/`unfollow`,
  `tp <player>`, `copyplayerpos`, `copyplayerinfo`, `playerinfo` and `players`.
  Name resolution prefers an exact Name/DisplayName, then a unique prefix or
  substring; an ambiguous query lists the candidates instead of guessing.
  Follow re-binds the camera after the target respawns and stops automatically
  when the target leaves; re-execution restores your own camera.
- **Servers / anti-idle (0.7.0):** `jobid`, `serverinfo`, `copyjobid` and
  `joinserver <jobId>` use `TeleportService`. `hop` asks Roblox to place you in
  a fresh server of the same place - there is no public client API for
  "least-populated server", so this menu does not pretend to filter by player
  count. `antiidle` sends periodic activity through Roblox's `VirtualUser`
  service and switches itself off with a clear error when the executor does not
  expose it. Server anti-cheat can still rubber-band client teleports.
- `Auto Click Detectors` / `Auto Touch Parts` fire every ClickDetector / TouchTransmitter in
  the workspace on a configurable interval. They require the `fireclickdetector` /
  `firetouchinterest` executor globals; the toggles turn themselves back off with a
  notification if the executor lacks them. Descendant lists are cached for 3
  seconds instead of rescanning the whole workspace every interval.
- **Player Guard (AFK):** after the configured timeout without input (keyboard, mouse,
  touch, gamepad - menu clicks count) you are considered AFK and the guard watches for
  other players inside the detect radius. The nearest one within range triggers an escape
  teleport (default 150 studs) directly away from them, with a 3 s cooldown between
  escapes. Destinations are raycast-validated - mostly clear path plus walkable ground -
  so the escape never drops you into the void; when no direction qualifies it recovers to
  the last spot where you stood on solid ground (and stays put if even that is gone). An
  anti-void watchdog restores you to that safe spot if you start falling while AFK.
  `Trigger: Always` keeps the escape guard running while you are active.
  `Test: Escape Nearest Player` performs one escape on demand so landing spots can be
  checked in-game. Server anti-cheat can rubber-band client teleports, same as the other
  teleport features.
- **Persistence:** by default `Remember Toggles on Load` is **off**, so every run (including a
  server hop) starts with all feature toggles off - only non-feature settings (open key,
  accent, background, waypoints, saved position) persist. Turning it off is **non-destructive**:
  the saved toggle values stay in the config file and are merged back on the next save unless
  you explicitly change that feature in the current session. Slider values you actually drag
  (WalkSpeed, JumpPower, Gravity, FOV, Clock Time, Workspace Visibility, ...) are saved and
  re-applied on load and after respawn, so the numbers you set stick; sliders you never touch
  keep their defaults and are not forced on the game. Turn `Remember Toggles on Load` on to
  restore active features across runs. `Auto-Save` (default on) writes `ModMenuConfig.json` on
  every change; turn it off to persist only when you press `Save Now`. `Reset Toggles Now`
  switches every feature off immediately, and `Wipe Saved Config` stops every feature, restores
  movement/gravity/FOV/lighting/workspace visibility and the camera, deletes the file and
  resets in-memory state + widgets.
- **SakuraVibes999's Reviz Admin:** Utilities > `SakuraVibes999's Reviz Admin` fetches `reviz.lua` from the repo and runs it
  through `loadstring`, dropping in the revived Reviz command bar (prefix `;`). Turning the
  toggle off calls the script's own `RevizAdminUnload` hook. Press `;` to focus the bar, or
  `;cmds` for the command list. Requires network access and `reviz.lua` at the repo root.
- **Grac3Haz3Lion's ShatterVast Admin:** Utilities > `Grac3Haz3Lion's ShatterVast Admin` is a separate, optional admin script
  (independent from Reviz). It fetches `shattervast.lua` from the repo and runs the improved
  ShatterVast command bar (prefix `;`). Turning it off calls the script's `ShatterVastUnload`
  hook; re-enabling cleans up the previous run first, so bars never stack. Press `;` to focus
  the bar, or `;cmds` for the command list. Both ShatterVast and Reviz use the `;` prefix, so
  enable only one at a time.
- **Background image:** the menu uses `ModMenuBackground.png` (or `picture.png`) from the
  executor's workspace folder via `getcustomasset` when it already exists. A missing file is
  downloaded in a background task, so the first UI paint never waits on the network; the image
  is swapped in when the fetch finishes. If `getcustomasset` is unavailable it falls back to
  the uploaded decal id in `BACKGROUND_ASSET_ID` (`src/ui/menu.lua`), then to a solid themed
  background.
- **Remote assets:** every remaining download (loader, Reviz / ShatterVast payloads, background
  image) uses `ModMenu.Config.repoBase` in `src/core/config.lua`. If the repository moves, change
  that single value instead of editing each feature file. Dex no longer downloads a payload.
- **Dex Explorer (0.8.2):** self-contained `src/features/dex_core.lua` +
  `dex_ui.lua`. The old root `dex.lua` was an embedded Dex 2.x payload that
  fetched the Roblox API dump and ReflectionMetadata at runtime, which is why
  Properties could be blank. The new tree discovers services from the reference
  order plus the live DataModel (including later services), supports plain /
  `/isa` / `/remotes` / `/bindables` / `/scripts` / `/services` / `/players` /
  `/rad` / `/class` / `/name` search, selection, expand/collapse, refresh and a
  filterable Properties pane. Editing is type-aware and guarded. If the executor
  exposes `getproperties`, that list is used; otherwise a curated per-class
  fallback is shown. See `docs/DEX.md` for provenance, limits and the exact
  lifecycle/ownership rules.

## What's new in 0.8.2

Live startup hotfix. All 96 commands keep their public behaviour.

- **Dex startup crash fixed:** `Theme.stroke` is the UIStroke helper function,
  so it cannot also be the pink stroke `Color3`. The colour moved to
  `Theme.strokeColor`; Dex now passes that value to `UIStroke.Color`,
  `TextColor3` and `ScrollBarImageColor3`. This removes the live
  `Unable to assign property Color. Color3 expected, got function` failure.
- **Strict typed test mock:** the bundle mock now rejects wrong types for common
  GUI properties (Color3, string, boolean, number, EnumItem, Vector2, UDim2,
  UDim, CFrame, Vector3) instead of silently accepting them. New regressions
  prove a function cannot be assigned to `BackgroundColor3`, `TextColor3` or
  `UIStroke.Color`, and that the theme helper and colour stay separate.
- **Tests:** 129 focused checks + 96-command smoke + Luau compile. Version
  0.8.2 everywhere.

## What's new in 0.8.1

Dex correctness/hardening release. All 96 commands keep their public behaviour.

- **Live refresh isolation:** `DescendantAdded`/`DescendantRemoving` handlers
  ignore the Dex GUI and the Sakura menu GUI, never schedule a refresh from
  their own render, and invalidate only the nearest cached branch. Changes in
  collapsed/untouched branches wait for lazy expansion instead of rebuilding the
  whole tree; direct changes under an expanded node still update immediately.
- **Enums:** real `EnumItem.EnumType` objects are resolved through protected
  indexing, `GetEnumItems()` and `tostring` fallbacks. Case-insensitive item
  names and qualified `Enum.Type.Item` text both work; the bundled mocks now use
  realistic Enum objects instead of string types.
- **Editing fidelity:** descriptors carry a separate `EditText` (`Color3` hex,
  bare full-precision Vector2/3, UDim/UDim2 components, raw untruncated strings,
  CFrame position). `ValueText` remains the display form. Parsing accepts both,
  decodes quoted escapes/control characters, and CFrame position edits preserve
  the full rotation.
- **Selection/refresh:** selection is keyed by Instance identity, so a refresh
  or filter cannot lose the selected object or its property pane. Auto refresh
  leaves a focused in-progress property editor alone, and the Properties
  `CanvasPosition` survives same-instance renders/filters.
- **Editability:** read-only rules are per property/type rather than global name
  blocks. `ImageLabel.Image`, `Decal.Texture`, `Sound.SoundId`, `WorldPivot` and
  assembly velocities are editable; `Script.Source`, `MeshPart.MeshId`, derived
  and instance-valued fields stay read-only, and unsupported types are marked
  read-only with a reason instead of exposing failing boxes. BrickColor,
  NumberRange and Rect gained safe editors.
- **Search/scale:** `/rad` caches the local root position once per search,
  reports invalid/non-negative-radius errors, `/isa` resolves base classes
  case-insensitively, whitespace is the normal all-filter, and every documented
  mode (`/remotes`, `/bindables`, `/scripts`, `/services`, `/players`, `/rad`,
  `/class`, `/name`, `/isa`, text) is covered. Rendered tree rows are capped
  (500 by default) with an explicit "showing first N of M" status.
- **Properties plumbing:** executor `getproperties` handles maps, lists and
  empty results, drops functions/signals, and merges with the curated fallback.
  Parsing and writes are pcall-guarded through one UI `setProperty` path;
  tree/item caches use weak keys.
- **Dex lifecycle:** `Dex.isOpen` tolerates malformed handles and falls back to
  a handle's Root/parent chain.
- **Tests:** 127 focused checks (12 new regression groups) plus the 96-command
  smoke test and Luau compile checks. Mocks now exercise realistic enum/CFrame
  types, descendant signals and bounded `task.delay` draining.
- **Version:** 0.8.1 across `state.lua`, `build.py`, `config.lua`, docs and
  `dist/ModMenu.lua`.

## What's new in 0.8.0

Dex repair/upgrade release. All 96 commands keep their public behaviour.

- **Dex rebuilt:** replaced the runtime-loaded Dex 2.x payload with a native,
  self-contained explorer. Service discovery now includes Workspace, Players,
  CoreGui, CorePackages, Lighting, MaterialService, NetworkClient,
  PlatformLibraries, ReplicatedFirst/Storage, ServerScriptService/Storage,
  StarterGui/Pack/Player, Teams, SoundService, TextChatService, Chat,
  VoiceChatService, LocalizationService, TestService and later/dynamic services.
- **Tree/selection:** lazy child population, expand/collapse, expand/collapse
  selected, refresh, selected-node highlighting, debounced live descendant
  refresh, and path display.
- **Search:** text plus `/isa`, `/remotes`, `/bindables`, `/scripts`, `/services`,
  `/players`, `/rad`, `/class` and `/name`; search shows ancestors, reports
  errors/no matches and caps traversal so huge CoreGui/CorePackages trees do not
  freeze the client.
- **Properties:** executor `getproperties` when available, curated fallback
  otherwise; case-insensitive filtering by name/value/category; category headers;
  attributes; read-only markers. Safe typed editing for booleans, numbers,
  strings, enums, Color3, Vector2/Vector3, UDim/UDim2, CFrame and attributes;
  `ClassName`, `Parent`, source/asset IDs, absolute fields and identity fields
  are refused.
- **Lifecycle/ownership:** serialized generation-guarded mounts, failure toggle
  sync, debounced live updates, and attribute-only cleanup
  (`ModMenuDexOwned`) under `gethui`/CoreGui/PlayerGui. Generic foreign GUI names
  are never swept.
- **Reference/provenance:** local `dex++/out.lua` (Dex++ 3.0 by Chillz) was
  inspected read-only as the visual/interaction reference; it is not fetched,
  executed during build/tests or redistributed. See `docs/DEX.md`.
- **Tests:** new `tests/test_dex_core.lua` (service/later-service population,
  tree/expand, selection->Properties, property filter, search filters, editing
  guards, attributes, paths/icons) and rewritten bundle payload tests (native
  window, later services, selection/edit, search, reopen, failure toggle, foreign
  GUI ownership). Full suite: 115 focused checks + bundle smoke test + Luau
  compile checks.
- **Version:** 0.8.0 across `state.lua`, `build.py`, `config.lua`, docs and
  `dist/ModMenu.lua`; build/loader order now includes `dex_core` and `dex_ui`
  before `dex`.

## What's new in 0.7.1

Correctness/hardening release. No command was removed: all 96 commands and their
public behaviour are preserved.

- **Payload GUI ownership (Dex / Reviz / ShatterVast):** removed every global
  recursive name sweep. Each payload now snapshots the candidate containers,
  adopts only GUIs created under its own holder, tags them with a
  `ModMenu*Owned` attribute and adopts that tag on later runs. Generic game
  GUIs named `MainMenu`, `Intro`, `Window`, `Context`, `CommandBar`,
  `Notification` or `InfoGUIv2` are never destroyed. Stale async cleanup is
  generation-guarded, and Reviz/ShatterVast loads are serialized like Dex.
- **Failed payloads** (fetch/compile/run or "ran but no GUI") now switch their
  toggle back off and synchronize the widget instead of leaving a stuck ON.
- **Wipe/Panic/reset** restore movement, jump, hip height, gravity, FOV,
  lighting, workspace transparency/anchoring and the follow/view camera,
  synchronize canonical state plus every widget, and clear the touched flags so
  nothing is re-applied after the reset. Palette-recorded `wipe` no longer
  recreates `ModMenuConfig.json` (history is recorded before execution).
- **Workspace Visibility restore** now resets the slider state, clears
  `touched` and updates the widget (not just part transparency).
- **Fly/Float** enable and cleanup are idempotent and destroy every owned
  duplicate mover/attachment, including after a respawn.
- **PlatformStand** snapshots once, survives respawn with a nil-safe original,
  and never overwrites the snapshot on a double enable.
- **FOV** re-applies on respawn and on a `CurrentCamera` swap when the user has
  touched the slider; Panic/Wipe clear the flag when they restore it.
- **openKey** has one canonical setter: `State.settings.openKey` and
  `State.strings["settings.openKey"]` (plus the dropdown) always agree after
  commands, config load, reset and wipe.
- **View/unview/panic/wipe** stop a running follow; a failed new follow leaves
  the previous follow target and camera untouched.
- **Loader** failures are module-aware. A core module failure aborts the boot
  with one clear warning; optional modules warn and the rest continues.
- **Player Guard** drops its grounded spot and cooldown when the character root
  changes; **PlayerRemoving** refreshes the player dropdown deferred.
- **World tools** skip Terrain and wrap per-part workspace operations in
  `pcall`; click-delete restores each part individually and falls back to
  Workspace if the original parent was destroyed.
- **Keybind restore** resolves normalized-name collisions deterministically
  (canonical spelling wins) instead of silently overwriting; **waypoint cap**
  validation always keeps the current PlaceId; **compat** file wrappers no
  longer nest on re-execution; the background image fetch is asynchronous.
- **Tests:** 101 offline checks (up from 76), including new feature-level bundle
  suites for foreign-GUI ownership, payload failure, fly/float idempotency,
  PlatformStand respawn, FOV respawn, follow/view/panic, workspace restore and
  palette wipe, plus core regressions for rememberToggles, openKey, keybind
  collisions, waypoint priority and loader failures. `dist/ModMenu.lua` and the
  loader are compile-checked.
- Version bumped to **0.7.1** across `state.lua`, `build.py`, `config.lua`,
  docs and `dist/ModMenu.lua`.

## What's new in 0.7.0

- **Per-PlaceId named waypoints** (`src/core/waypoints.lua`,
  `src/features/waypoints.lua`): save/goto/list/delete/clear, UI management,
  optional neon markers, caps/validation, safe teleport through
  `Protection.bypass`, and automatic migration of the old single waypoint list
  plus `savedPosition` compatibility.
- **ESP overhaul** (`src/features/visual.lua`): team check, max distance,
  fill/outline controls, name/health/distance BillboardGui labels, throttled
  4 Hz scans, and cleanup on player leave, respawn and re-execution.
- **Player utilities** (`src/core/players.lua`, `src/features/playerutil.lua`):
  ambiguity-aware partial names, teleport-to-player, spectate/view,
  follow/unfollow with automatic cleanup, copy position/info and a live player
  list.
- **QoL/server** (`src/features/qol.lua`): `VirtualUser` anti-idle, JobId/
  server info and copy, `joinserver` via `TeleportService`, and a clearly
  labeled server hop (Roblox picks the server; no fake player-count filtering).
- **Reliability:** `gethui` duplicate-window cleanup, stale-camera avoidance,
  re-execution restoration of FOV/gravity/ClockTime/slider snapshots,
  `rejoinQueued` reset on teleport failure, shared wipe widget/dropdown sync,
  and cached interaction descendant scans.
- **Config schema 3** with per-place waypoints, duplicate/name/place caps and
  migrations; tests now cover waypoint/player logic (76 focused unit checks)
  plus the expanded 96-command bundle smoke test and compile checks.
- Version bumped to **0.7.0** across `state.lua`, `build.py`, `loader.lua`
  docs and `dist/ModMenu.lua`.

## What's new in 0.6.0

- **Actions layer** (`src/core/actions.lua`): toggles, sliders and dropdowns now
  share one state hub. Widgets register sync callbacks; commands, keybinds and
  the palette call the same `setToggle`/`setNumber`/`setString`, so a command
  and a click can never drift apart and duplicate controls stay in sync.
  Constructing a widget still does not run its feature.
- **Command registry/parser** (`src/core/commands.lua`): case-insensitive names
  and aliases, quote-aware tokens, `&&` chaining, typed argument validation
  (boolean/number/choice/rest), history, suggestions and `help`/`cmds` output.
  No arbitrary Lua evaluation.
- **Command palette** (`src/ui/palette.lua`): themed overlay with autocomplete,
  descriptions, transcript, `Ctrl+K` hotkey and `>_` title-bar button,
  TextBox/gameProcessed-safe input, Escape close and history navigation.
- **Commands/aliases** (`src/features/commandset.lua`): movement, visuals,
  character, utility, protection, teleport, players/info, panic, version,
  keybinds and settings - reusing existing feature functions and the protection
  teleport bypass.
- **Persistent keybinds** (`src/core/keybinds.lua`): `bind`/`unbind`/`binds`
  with normalised key names, reserved-key and conflict handling, TextBox-safe
  dispatch and re-execution cleanup.
- **Config schema 2** (`src/core/config.lua`): versioned, validated,
  backward-compatible settings with keybinds/history, non-finite rejection,
  range clamping, size caps and surfaced save failures.
- **Build/tests:** `build.py` now wraps each module in its own block to stay
  under Luau's register limit, and `tests/` runs 55 focused unit checks plus a
  full-bundle boot smoke test (75 commands, palette hotkey, keybinds, panic),
  loader/version consistency checks and a `luau-compile` syntax check.

## What's new in 0.5.0

- **Sakura UI polish** (src/ui): refined plum/sakura palette with UIGradient
  depth, animated knob switches, slider thumbs + right-aligned value labels,
  a moving active-tab indicator in the sidebar, TweenService hover/press
  animations, a pop-in/out window animation, and toast notifications that
  slide in, stack and auto-dismiss.
- **Fly rework:** now uses a LinearVelocity constraint (BodyVelocity fallback)
  with framerate-independent velocity smoothing for gliding starts/stops;
  mover + attachment are destroyed on toggle off and respawn.
- **Reliability fixes:** ESP highlights are removed when a player leaves;
  Invisible / Block Hats / Platform Stand restores now also run when toggled
  off without a live character (no stale snapshots across respawns); Tool
  Reach's per-frame sweep is throttled; Tool Grabber no longer yields inside
  its event handler (`task.defer`); per-part closure allocations removed from
  the Auto Touch loop; services resolve through `cloneref` in a pcall.

## What's new in 0.4.6

- **Player Guard (AFK)** (Protection tab): auto-escapes away from nearby players while
  you are AFK, with raycast-validated escape destinations, anti-void fallback to your
  last grounded spot, and an optional `Always` trigger mode.

## Fixes in 0.4.5

- Re-executing the menu now **reverts every active effect** before `State` is replaced
  (Noclip, Lock Workspace, Workspace Visibility, Fullbright, Invisible, Click Delete hidden
  parts, Block Hats, Hide Other GUIs, Tool Reach, a running exploiter payload), instead of
  leaving them applied and un-togglable.
- `Fly` and `Float Platform` recreate their BodyMover on the new character after a respawn
  instead of re-parenting a destroyed instance (which errored every frame and killed the
  feature until it was toggled off/on).
- `Click Teleport` and `Click Delete` use `UserInputService` with the `gameProcessed` filter,
  so clicking the menu (or any game GUI) no longer teleports you or deletes the part behind
  the window.
- `Block Hats` now also hides MeshPart-based (modern) hats, not just classic `SpecialMesh` hats.
- `Invisible` also zeroes the Humanoid name/health display, so the floating nametag is hidden.
- `No Limbs` combined with `No Arms` / `No Legs` no longer desyncs: the limb groups are
  recomputed from the toggles in one pass.
- `Reset Movement` pushes the restored values back into the sliders, and `Wipe Saved Config`
  re-syncs the Settings UI (open-key dropdown, preference toggles, background).
- `Copy Position` no longer claims "Copied" on executors without a clipboard function, and
  `Anti-Lag` restores the original rendering quality when switched off.
- Dex / Reviz / ShatterVast no longer stay loaded if you switch the toggle off before the
  remote script finishes loading.

## Fixes in 0.4.4

- `Auto Click Detectors` now passes a numeric distance to `fireclickdetector`, and
  `Auto Touch Parts` passes args in the correct `(part, toucher, state)` order, so touches
  actually land on the target part.
- `Lock Workspace` and `Workspace Visibility` no longer touch character/NPC rigs, so locking
  no longer freezes you.
- `Noclip` restores each part's original `CanCollide` instead of forcing it on, and
  `Float Platform` re-attaches after respawn.
- Movement-stat sliders and all character toggles re-apply after respawn.
- `Fullbright` / `Remove Fog` snapshot and restore Lighting (Brightness, ClockTime,
  GlobalShadows, FogEnd, FogStart) instead of clobbering it.
- `No Limbs` / `No Arms` / `No Legs` hide limbs safely without breaking the rig.
- `Teleport to Spawn` finds spawns anywhere in the workspace and reports when none exist.
- Player dropdowns refresh as players join/leave; re-executing the menu reverts the active
  features (see 0.4.5), disconnects the old feature loops/connections, and destroys the old
  window, so re-running never stacks menus; `Hide Other GUIs` only re-enables GUIs it disabled.

## Credits

- Service / capability / config approach adapted from Infinite Yield.
- Window / container approach adapted from TopKek.
