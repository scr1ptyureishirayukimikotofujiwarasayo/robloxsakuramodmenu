"""Run the offline Lua test suite against the real src/ core modules.

The tests need a Luau runtime (the source uses Luau syntax). This runner stages
each tested module into tests/.build/ with a trailing `return true` (Luau's
require insists on a return value) and executes every tests/test_*.lua file in a
fresh process, so module-level state never leaks between files.

Usage:
    python tests/run_tests.py --luau C:\\path\\to\\luau.exe
    LUAU=/path/to/luau python tests/run_tests.py

Exit codes: 0 all passed, 1 failures, 2 runtime/usage problem.
"""
import argparse
import ast
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TESTS = os.path.join(ROOT, "tests")
BUILD = os.path.join(TESTS, ".build")

# Only the modules that are pure enough to run outside Roblox.
STAGED = {
    "state": "src/core/state.lua",
    "actions": "src/core/actions.lua",
    "waypoints": "src/core/waypoints.lua",
    "players": "src/core/players.lua",
    "config": "src/core/config.lua",
    "commands": "src/core/commands.lua",
    "keybinds": "src/core/keybinds.lua",
    "dex_core": "src/features/dex_core.lua",
    "bundle": "dist/ModMenu.lua",
    "loader": "loader.lua",
    "loader_core": "loader.lua",
}

# Luau's require gives every module its own sandboxed global table. Re-declare
# the mock environment inside each staged module, pointing at the one shared
# harness table so ModMenu/State really are shared. `_G` in the luau CLI is a
# readonly table; compat.luau writes to it, so replace the name with a table.
PRELUDE = """local __H = require("../{env}")
_G = {{}}
ModMenu = __H.ModMenu
Enum = __H.Enum
typeof = __H.typeof
warn = __H.warn
Color3 = __H.Color3
Vector2 = __H.Vector2
Vector3 = __H.Vector3
UDim = __H.UDim
UDim2 = __H.UDim2
CFrame = __H.CFrame
BrickColor = __H.BrickColor
NumberRange = __H.NumberRange
Rect = __H.Rect
task = __H.task
Instance = __H.Instance
game = __H.game
loadstring = __H.loadstring or loadstring
getproperties = __H.getproperties
TweenInfo = __H.TweenInfo
ColorSequence = __H.ColorSequence
isfile = __H.fsApi.isfile
readfile = __H.fsApi.readfile
writefile = __H.fsApi.writefile
delfile = __H.fsApi.delfile
makefolder = __H.fsApi.makefolder
isfolder = __H.fsApi.isfolder
"""


def find_luau(explicit):
    if explicit:
        return explicit
    env = os.environ.get("LUAU")
    if env:
        return env
    for name in ("luau", "luau.exe"):
        found = shutil.which(name)
        if found:
            return found
    return None


def stage_modules():
    shutil.rmtree(BUILD, ignore_errors=True)
    os.makedirs(BUILD)
    for name, relative in STAGED.items():
        path = os.path.join(ROOT, relative.replace("/", os.sep))
        with open(path, "r", encoding="utf-8") as handle:
            source = handle.read().replace("\r\n", "\n")
        staged = os.path.join(BUILD, name + ".lua")
        env = "roblox_mock" if name == "bundle" else "harness"
        if name in ("loader", "loader_core"):
            env = "roblox_mock"
        with open(staged, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(PRELUDE.format(env=env) + "\n" + source.rstrip("\n") + "\n")
            # loadstring needs a return value to be require-able; scripts that
            # already end in `return _G.ModMenu` must not get a second return.
            if name not in ("loader", "loader_core"):
                handle.write("return true\n")


def syntax_check(luau):
    """Compile the generated bundle and the loader when luau-compile is nearby."""
    compiler = os.path.join(os.path.dirname(luau), "luau-compile.exe")
    if not os.path.isfile(compiler):
        compiler = os.path.join(os.path.dirname(luau), "luau-compile")
    results = []
    for relative in ("dist/ModMenu.lua", "loader.lua"):
        target = os.path.join(ROOT, relative.replace("/", os.sep))
        if not os.path.isfile(compiler) or not os.path.isfile(target):
            continue
        result = subprocess.run(
            [compiler, "--null", target],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        results.append((relative, result.returncode, (result.stdout or "") + (result.stderr or "")))
    return results


def check_loader_order():
    """build.py ORDER and loader.lua MODULES must describe the same files."""
    build_path = os.path.join(ROOT, "build.py")
    loader_path = os.path.join(ROOT, "loader.lua")
    with open(build_path, "r", encoding="utf-8") as handle:
        tree = ast.parse(handle.read())
    order = None
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Name) and target.id == "ORDER":
                    order = ast.literal_eval(node.value)
    if order is None:
        return False, "build.py ORDER not found"
    with open(loader_path, "r", encoding="utf-8") as handle:
        loader = handle.read()
    match = re.search(r"local MODULES = \{(.*?)\n\}", loader, re.S)
    if not match:
        return False, "loader.lua MODULES list not found"
    loader_order = re.findall(r'"src/(.+?\.lua)"', match.group(1))
    expected = [name + ".lua" for name in order]
    if loader_order != expected:
        return False, "loader.lua order differs from build.py ORDER:\n%s\n%s" % (
            expected,
            loader_order,
        )
    return True, "build.py ORDER and loader.lua match (%d modules)" % len(order)


def check_versions():
    with open(os.path.join(ROOT, "src", "core", "state.lua"), "r", encoding="utf-8") as handle:
        state = handle.read()
    match = re.search(r'ModMenu\.Version\s*=\s*"([^"]+)"', state)
    if not match:
        return False, "ModMenu.Version not found in state.lua"
    with open(os.path.join(ROOT, "build.py"), "r", encoding="utf-8") as handle:
        build = handle.read()
    build_match = re.search(r'VERSION = sys\.argv\[1\].*?"([^"]+)"', build)
    if not build_match:
        return False, "build.py default VERSION not found"
    if match.group(1) != build_match.group(1):
        return False, "version mismatch: state=%s build=%s" % (match.group(1), build_match.group(1))
    return True, "version %s consistent" % match.group(1)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--luau", help="path to the luau executable")
    parser.add_argument("--keep", action="store_true", help="keep tests/.build")
    parser.add_argument("--no-build", action="store_true", help="use the existing dist/ModMenu.lua")
    args = parser.parse_args()

    luau = find_luau(args.luau)
    if not luau or not os.path.isfile(luau):
        print("error: Luau CLI not found. Pass --luau <path> or set LUAU.")
        print("Download: https://github.com/luau-lang/luau/releases (luau-windows.zip)")
        return 2

    failures = 0

    if not args.no_build:
        build = subprocess.run(
            [sys.executable, os.path.join(ROOT, "build.py")],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=ROOT,
        )
        print((build.stdout or "").rstrip())
        if build.returncode != 0:
            print((build.stderr or "").rstrip())
            print("error: build.py failed")
            return 2

    for name, check in (("loader order", check_loader_order), ("version", check_versions)):
        ok, message = check()
        print(("ok   " if ok else "FAIL ") + name + ": " + message)
        if not ok:
            failures += 1

    stage_modules()

    test_files = sorted(
        name for name in os.listdir(TESTS) if name.startswith("test_") and name.endswith(".lua")
    )
    if not test_files:
        print("error: no tests/test_*.lua files found")
        return 2

    for name in test_files:
        path = os.path.join(TESTS, name)
        print("=" * 60)
        print(name)
        print("=" * 60)
        result = subprocess.run(
            [luau, path],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=ROOT,
        )
        output = (result.stdout or "") + (result.stderr or "")
        print(output.rstrip())
        if result.returncode != 0:
            failures += 1
            print("-> FAILED (exit %d)" % result.returncode)

    checked = syntax_check(luau)
    if checked:
        for relative, code, output in checked:
            print("=" * 60)
            print("luau-compile " + relative)
            print("=" * 60)
            print((output or "ok").rstrip())
            if code != 0:
                failures += 1
                print("-> FAILED (exit %d)" % code)

    if not args.keep:
        shutil.rmtree(BUILD, ignore_errors=True)

    print()
    if failures:
        print("RESULT: %d failure(s)" % failures)
        return 1
    print("RESULT: all tests passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
