# Offline tests

Focused tests for the parts of the menu that do not need Roblox: the command
parser/registry, config validation, the Actions state hub, keybinds, waypoint
list logic and player-name resolution.

The source is Luau, so a Luau CLI is required. Get `luau-windows.zip` from
<https://github.com/luau-lang/luau/releases> and point the runner at
`luau.exe`:

```powershell
python tests/run_tests.py --luau C:\tools\luau\luau.exe
# or
$env:LUAU = "C:\tools\luau\luau.exe"
python tests/run_tests.py
```

The runner:

1. stages `src/core/{state,actions,waypoints,players,config,commands,keybinds}.lua`,
   `src/features/dex_core.lua`, `dist/ModMenu.lua` and `loader.lua` into
   `tests/.build/` (appending `return true`, because Luau's `require` needs a
   return value; the loader already returns), with a prelude that installs the
   mock environment;
2. runs every `tests/test_*.lua` in a fresh process;
3. if `luau-compile` sits next to `luau`, compiles `dist/ModMenu.lua` and
   `loader.lua` with `--null` as a syntax/compile check;
4. removes `tests/.build/` again unless `--keep` is passed.

`tests/harness.lua` is the core mock: in-memory `writefile`/`readfile` (with a
switch to simulate a full disk), realistic Enum objects (`EnumType` is an Enum,
not a string), rotation-aware `CFrame`, `Color3`/`Vector2`/`Vector3`/`UDim2`/
`BrickColor`/`NumberRange`/`Rect`, bounded `task.defer`/`task.delay` queues, a
fake `UserInputService` signal and notification capture.
`tests/roblox_mock.lua` is the richer bundle mock: parented Instances with
attributes and property/child/descendant signals, base-class-aware `IsA`, strict
typing for common GUI properties (Color3, string/boolean/number/EnumItem,
Vector2/UDim2/UDim/CFrame/Vector3), a real character + Humanoid + root part,
PlayerGui/CoreGui, `Workspace` parts and Terrain, a controllable `HttpGet`,
bounded timers, and swappable fake payloads for Reviz/ShatterVast. Dex is native
and tested through the real bundle. `tests/json.lua` is a small encoder/decoder
for the config round-trip.

Coverage (129 checks):

- `test_commands.lua` – tokenizer (quotes/escapes), `&&` chaining, case/alias
  lookup, typed argument validation, unknown-command suggestions, failure
  aggregation, no `loadstring` path, history, help output.
- `test_config.lua` – wrong types/non-finite rejection, range clamping,
  schema-1/2 migration to per-place waypoints, newer-schema handling, corrupt
  JSON, schema-3 save, waypoint name/place/cap validation, new numeric limits,
  autoSave skip, write-failure surfacing, caps, wipe.
- `test_actions.lua` – no apply on registration, single apply, widget sync
  fan-out, duplicate callback dedupe, clamping, touched tracking, bulk reset,
  saved restore, persistence suppression, legacy `UI.*` aliasing.
- `test_keybinds.lua` – key normalisation, reserved keys, unknown commands,
  rebind/duplicate messages, persistence, dispatch, restore cleanup and
  gameProcessed/TextBox/palette guards.
- `test_waypoints.lua` – name cleaning/trimming/caps, index/name lookup,
  add/update and capacity limits, delete/clear, formatting.
- `test_players.lua` – exact Name/DisplayName, unique prefix/substring,
  ambiguity reports, invalid queries, team comparison and info formatting.
- `test_regressions.lua` (0.7.1) – history-before-execution (palette wipe),
  non-destructive `rememberToggles=false`, openKey settings/strings sync,
  keybind normalisation collisions, current-place waypoint cap priority.
- `test_loader.lua` (0.7.1) – module-aware fetch failure for an optional
  module, and clean abort on a core module failure.
- `test_dex_core.lua` (0.8.2) – service discovery including later/dynamic
  services, lazy tree population, expand/collapse, selection -> properties,
  property filtering, every documented search mode (`/isa` base classes,
  `/remotes`, `/bindables`, `/scripts`, `/services`, `/players`, `/rad`,
  `/class`, `/name`, text/whitespace), invalid radius errors, traversal/row
  caps, live-shaped enum resolution, constructor/display round trips,
  long/escaped strings, CFrame rotation preservation, per-type editability,
  map/list/empty `getproperties` merging, and cached `/rad` root reads.
- `test_payloads.lua` (0.8.2) – typed-mock Color3 rejection, theme
  stroke-helper/colour separation, the native Dex window opens, exposes later
  services, selects/edits properties, searches, reopens without stacking,
  preserves selection by Instance identity across refresh, preserves a focused
  editor and Properties scroll position during auto refresh, filters its own
  and the menu's GUI descendant events, avoids refreshing collapsed branches,
  caps rendered rows with a truncation status, tolerates malformed Dex handles,
  clears its toggle on failure and never destroys foreign generic-named GUIs
  (PlayerGui `MainMenu`/`Intro`/`Window`/`Context`/`CommandBar`/`Notification`/
  `InfoGUIv2`). Reviz/ShatterVast ownership and failure paths remain covered.
- `test_features.lua` (0.7.1) – idempotent fly/float movers, PlatformStand
  snapshot across respawn, FOV reapply on respawn/camera swap, workspace
  visibility state/touched/widget reset, click-delete per-part restore,
  follow/view/failed-follow/panic camera ownership, and palette wipe restoring
  everything without recreating the config.
- `test_bundle.lua` – stages the real `dist/ModMenu.lua`, boots it against
  `tests/roblox_mock.lua` (permissive Instances/services) and checks version,
  96 registered commands, waypoint/player/ESP/server commands,
  command→state→widget wiring, `Ctrl+K`, keybinds and `panic`.

The runner also fails when `build.py` `ORDER` and `loader.lua` `MODULES`
disagree, or when `build.py`'s default version and `ModMenu.Version` in
`state.lua` drift.

These are not a substitute for an in-game pass (Roblox instances, GUI input and
executor APIs are mocked), but they run the real core source.
