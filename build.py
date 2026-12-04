"""Concatenate src modules into dist/ModMenu.lua.

The bundle is a plain concatenation in dependency order: every module assigns
onto the shared ModMenu table, and dist is executed as one chunk.

Source files may be `.luau` (local project) or `.lua` (the GitHub repo); the
resolver accepts either.

Usage:  python build.py [version]

Keep the default version here in sync with ModMenu.Version in
src/core/state.lua (the banner is generated from this argument).
"""
import os
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
VERSION = sys.argv[1] if len(sys.argv) > 1 else "0.8.2"

ORDER = [
    "core/compat",
    "core/services",
    "core/notify",
    "core/state",
    "core/actions",
    "core/waypoints",
    "core/players",
    "core/config",
    "core/commands",
    "core/keybinds",
    "ui/theme",
    "ui/components",
    "ui/menu",
    "ui/palette",
    "features/movement",
    "features/visual",
    "features/character",
    "features/waypoints",
    "features/playerutil",
    "features/utility",
    "features/teleport",
    "features/world",
    "features/qol",
    "features/protection",
    "features/interaction",
    "features/misc",
    "features/dex_core",
    "features/dex_ui",
    "features/dex",
    "features/reviz",
    "features/shattervast",
    "features/commandset",
    "init",
]

out = [
    "--!strict",
    "-- Mod Menu (client) - generated from local sources",
    "-- Version: " + VERSION,
    "",
]

for rel in ORDER:
    base = os.path.join(ROOT, "src", rel.replace("/", os.sep))
    path = None
    for ext in (".luau", ".lua"):
        if os.path.exists(base + ext):
            path = base + ext
            break
    if path is None:
        raise SystemExit("missing source: src/%s(.luau|.lua)" % rel)
    with open(path, "r", encoding="utf-8") as f:
        content = f.read().replace("\r\n", "\n").rstrip("\n")
    out.append("-- ===== src\\" + rel.replace("/", "\\") + os.path.splitext(path)[1] + " =====")
    # Wrap each module in its own block: locals stay private to the module and
    # their registers are reclaimed afterwards, keeping the single-chunk bundle
    # under Luau's 200-local limit.
    out.append("do")
    out.append(content)
    out.append("end")
    out.append("")

bundle = "\n".join(out)
dist_dir = os.path.join(ROOT, "dist")
os.makedirs(dist_dir, exist_ok=True)
target = os.path.join(dist_dir, "ModMenu.lua")
with open(target, "w", encoding="utf-8", newline="\n") as f:
    f.write(bundle)

print("wrote %s (%d bytes, %d lines)" % (target, len(bundle.encode("utf-8")), bundle.count("\n") + 1))
