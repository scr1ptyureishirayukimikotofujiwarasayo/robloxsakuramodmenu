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
   `dist/ModMenu.lua` and `loader.lua` into `tests/.build/` (appending
   `return true`, because Luau's `require` needs a return value; the loader
   already returns), with a prelude that installs the mock environment;
2. runs every `tests/test_*.lua` in a fresh process;
3. if `luau-compile` sits next to `luau`, compiles `dist/ModMenu.lua` and
   `loader.lua` with `--null` as a syntax/compile check;
4. removes `tests/.build/` again unless `--keep` is passed.

`tests/harness.lua` is the core mock: in-memory `writefile`/`readfile` (with a
switch to simulate a full disk), `Enum.KeyCode`, `Color3`/`Vector3`/`UDim2`,
`task`, a fake `UserInputService` signal and notification capture.
`tests/roblox_mock.lua` is the richer bundle mock: parented Instances with
attributes and property/child signals, a real character + Humanoid + root part,
PlayerGui/CoreGui, `Workspace` parts and Terrain, a controllable `HttpGet`, and
swappable fake payloads for Dex/Reviz/ShatterVast. `tests/json.lua` is a small
encoder/decoder for the config round-trip.

Coverage (101 checks):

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
- `test_payloads.lua` (0.7.1) – Dex/Reviz/ShatterVast never destroy foreign
  generic-named GUIs (PlayerGui `MainMenu`/`Intro`/`Window`/`Context`/
  `CommandBar`/`Notification`/`InfoGUIv2`), lazy/adopted GUI cleanup, and
  failed payload loads clearing + syncing their toggles.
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
