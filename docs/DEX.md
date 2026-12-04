# Dex Explorer 0.8.2

The 0.8.2 Dex integration is a self-contained explorer. It does not download a
payload, does not fetch the Roblox API dump, and does not parse ReflectionMetadata
at runtime.

## 0.8.2 live startup hotfix

`ModMenu.Theme` originally held `stroke = Color3.fromRGB(255, 150, 190)` and then
`ModMenu.Theme.stroke = stroke` replaced that key with the UIStroke helper
function (`src/ui/theme.lua`). `dex_ui.lua` still used `Theme.stroke` as the
colour for `UIStroke.Color`, `TextColor3` and `ScrollBarImageColor3`, so the live
client raised:

`Unable to assign property Color. Color3 expected, got function`

The colour is now `Theme.strokeColor`; `Theme.stroke` remains the helper. All
Dex colour references were updated. The bundle mock now validates common GUI
property types, including Color3, and regression tests assert that a function is
rejected for `BackgroundColor3`, `TextColor3` and `UIStroke.Color`.

## 0.8.1 review fixes

- **Live refresh:** `game.DescendantAdded`/`DescendantRemoving` handlers ignore
  both the Dex GUI and the Sakura menu GUI, ignore events raised while the
  explorer itself is rendering, and invalidate only the nearest branch that has
  cached rows. Events under collapsed/never-loaded branches do nothing until the
  branch is expanded. This removes the self-render refresh loop and prevents a
  busy game from rebuilding the entire tree for an unrelated instance.
- **Real EnumType:** `EnumItem.EnumType` is treated as the Enum object Roblox
  actually returns. Resolution uses protected indexing, `GetEnumItems()`,
  `tostring` and the global `Enum` registry as fallbacks. `Material.Wood`,
  `wood` and `Enum.Material.Wood` all resolve; a mismatched enum type is refused.
- **EditText vs ValueText:** every descriptor has `ValueText` (compact display)
  and `EditText` (full fidelity): `#RRGGBB` for Color3, bare full-precision
  components for Vector2/Vector3/UDim/UDim2, raw untruncated strings, and
  position-only CFrame text. The parser accepts either form, decodes quoted
  escapes (including control/hex/decimal/unicode escapes) and writes CFrame
  positions without resetting rotation.
- **Selection identity:** selection is stored as the Instance, not the node
  table. Refresh/filters rebuild nodes but keep the selected object, properties
  and row highlight.
- **Focused editor / scroll:** an auto refresh does not destroy a focused
  property editor. The Properties `CanvasPosition` is preserved for repeated
  renders of the same Instance and reset when the selection changes.
- **Editability:** read-only checks are per property/type. `Script.Source`,
  `MeshPart.MeshId`, derived/absolute values and instance-valued fields are
  read-only; writable GUI/audio/transform fields are not globally blocked.
  Unsupported types are marked read-only with a reason instead of showing an
  editor that always fails. BrickColor, NumberRange and Rect have safe editors.
- **Search/scale:** `/rad` resolves the local root and its Position once per
  search and reports `radius must be a non-negative number`; `/isa` resolves
  base classes case-insensitively; whitespace is the all filter; all documented
  modes are regression-tested. Tree rendering is capped (500 rows by default)
  and the status line reports `showing first N of M rows`.
- **Properties source:** executor `getproperties` supports maps, lists and empty
  results, skips functions/signals, and is merged with the curated fallback.
  Parsing/writes go through a pcall-guarded shared UI path; tree/item maps use
  weak keys so destroyed Instances do not accumulate.
- **`Dex.isOpen`:** malformed/partial handles no longer error; a Root/parent
  fallback and safe Parent/IsDescendantOf probing are used.

## Why the old integration looked broken

The 0.7.1 menu loaded the root `dex.lua` payload. That file is an older embedded
Dex build (its modules identify the upstream repo as `peyton2465/Dex`). Its
`Main.FetchAPI()` and `Main.FetchRMD()` fetch:

- `http://setup.roblox.com/<version>-API-Dump.json`
- `https://raw.githubusercontent.com/CloneTrooper1019/Roblox-Client-Tracker/roblox/ReflectionMetadata.xml`

Properties depends on the API class/member table built from those responses. If
either request is blocked, slow, or returns a non-200 body, the Properties pane
has no class data and stays empty. The same payload only shows a useful DataModel
tree when its elevated path can read protected services; several newer services
(`TextChatService`, `VoiceChatService`, `CorePackages`, `NetworkClient`,
`MaterialService`, `PlatformLibraries`, ...) were not in the old service list.
The narrow toolbar/properties layout in the reported screenshot matches that old
payload rather than Dex++.

## Local Dex++ reference

Primary reference inspected read-only:

- Path: `C:\Users\scr1pt\Desktop\ultra roblox mod menu\dex++\out.lua`
- Header: `Dex++`, `Version 3.0`, `Developed by Chillz`, described as a revival of
  Moon's Dex.
- Size: 563,947 bytes / 13,942 lines.
- SHA-256: `BE78D502E72BC2FEDADD10D4F3166F7D5D2B4546575B6E002C7F03A6537FF25E`.
- No explicit license or copyright block was present beyond that header. No
  Dex++ file is redistributed in this repository and `out.lua` is not executed by
  `build.py` or the offline tests. The local reference informed the tree /
  Properties / search layout and service ordering; the implementation in
  `src/features/` is original so the menu does not inherit Dex++'s runtime API/RMD
  downloads or its broader executor surface.

The root `dex.lua` file is kept only as the reviewed legacy payload for
comparison; the 0.8.2 loader never fetches or runs it. Legacy file SHA-256:
`29BD7BFF4E11623CE5EE8A13E6D7E83A0D8056E1558CE402CFAFD7FC89D59284`.
Its embedded `Main.Version` is `Beta 1.0.0` and its module source points at
`peyton2465/Dex`.

## Files

- `src/features/dex_core.lua` - pure model: service discovery, lazy tree,
  expand/collapse, search filters, property descriptors/encoding, safe editing,
  paths and class icons.
- `src/features/dex_ui.lua` - the window: tree rows, selection, search box,
  Expand/Collapse/Refresh/Clear, Properties filter, inline editing and status.
- `src/features/dex.lua` - lifecycle: serialized async mounts, generation guard,
  failure toggle sync and attribute-based cleanup.
- `tests/test_dex_core.lua` - offline model checks.
- `tests/test_payloads.lua` - bundle lifecycle/ownership checks.

## Functionality

- Complete service discovery from the static reference order plus
  `game:GetChildren()`, including later services and dynamic services.
- Lazy tree population; select, expand/collapse, expand/collapse selected, refresh.
  Descendant changes debounce and invalidate only the affected cached branch;
  Dex/menu GUI events and render-time events are ignored. Rendered rows are
  capped with a clear truncation status.
- Search: plain name/class/path text, `/isa <Class>` (case-insensitive, base
  classes included), `/remotes`, `/bindables`, `/scripts`, `/services`,
  `/players`, `/rad <n>` (root position cached once, invalid/negative values
  reported), `/class <Class>`, `/name <text>`. Whitespace is the all filter;
  traversal is capped (15,000 nodes by default) and reports when it stops.
- Properties: executor `getproperties` (maps/lists/empty results, functions and
  signals skipped) merged with a curated per-class fallback. Case-insensitive
  filter over name/value/category, category headers, attributes, read-only
  reasons and full-fidelity edit text.
- Safe editing: boolean, number, string (raw/long/escaped), EnumItem, Color3,
  Vector2/Vector3, UDim/UDim2, CFrame (position edits keep rotation), BrickColor,
  NumberRange, Rect and supported custom attributes. `ClassName`, `Parent`,
  absolute/derived values, player identity, `Script.Source`, `MeshPart.MeshId`
  and unsupported types are refused/marked read-only. Every parse and write is
  `pcall`-guarded through the same UI path.
- Paths (`game:GetService("Workspace")...`) and a glyph/colour icon set per class
  and service family.

## Lifecycle and ownership

- Opening is serialized with a generation counter. Toggling off while a mount is
  in flight bumps the generation; the late builder is destroyed and the next open
  waits rather than stacking windows.
- A failed mount (missing UI module, runtime error) destroys partial GUI state,
  turns `utility.dex` off and syncs the widget.
- The window is named `SakuraDexExplorer` and tagged
  `ModMenuDexOwned = true`. Cleanup only destroys the tracked handle and GUIs with
  that exact attribute under `gethui`, `CoreGui` and `PlayerGui`. It never
  searches by generic names (`Window`, `Context`, `MainMenu`, `Intro`, ...), so a
  game GUI with one of those names is untouched.
- Reopening after close, or re-executing the menu, adopts a leftover tagged GUI
  instead of leaking it.

## Known live-only limitations

- If the executor does not expose `getproperties`, the Properties list is the
  curated fallback: common Instance/BasePart/Model/Humanoid/Player/GUI/Lighting/
  Workspace/Camera/audio/script fields, not the full Roblox API surface.
- Some properties are intentionally read-only; game scripts and Roblox security
  can still reject writes that pass the client-side guards.
- Search traversal and rendered rows are capped so huge CorePackages/CoreGui
  trees cannot freeze the client; the status line reports both match/traversal
  truncation and "showing first N of M rows". The cap is 500 rows by default.
- Live-instance refresh is branch-local. A change inside a collapsed branch is
  picked up lazily when that branch is expanded; it does not force a background
  tree rebuild.
- This is an explorer, not all of Dex++: no script decompiler/viewer, console,
  saveinstance, model viewer or plugin marketplace. Those are separate features
  with larger executor requirements.
