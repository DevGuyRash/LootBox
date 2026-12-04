#!/usr/bin/env python3
"""Build the mod, run portable contracts, and optionally repeat them in native Kahlua."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

from build import ROOT, build


def fingerprint() -> str:
    digest = hashlib.sha256()
    for directory in ("Contents", "tests", "tools"):
        for path in sorted((ROOT / directory).rglob("*")):
            if path.is_file() and "__pycache__" not in path.parts:
                digest.update(path.relative_to(ROOT).as_posix().encode())
                digest.update(path.read_bytes())
    return digest.hexdigest()


def run(evidence: Path, name: str, command: list[str], *, env=None, timeout=180, cwd=ROOT) -> dict:
    log = evidence / f"{name}.log"
    started = time.monotonic()
    with log.open("w", encoding="utf-8") as output:
        result = subprocess.run(command, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT, timeout=timeout)
    print(f"{name}: {'PASS' if result.returncode == 0 else 'FAIL'}", flush=True)
    return {"name": name, "passed": result.returncode == 0, "exitCode": result.returncode,
            "elapsedSeconds": round(time.monotonic() - started, 3), "log": str(log)}


# The item card reads the game and nothing else: its modules name no other mod, ask which mods are
# active, or read a mod's globals or text keys. item-card-independence checks what the card shows;
# these check the source that could change it. The one exception is the tooltip hook in StorageView,
# which wraps NeatUI's extra lines so LootBox's own lines are drawn with them: the names marked True
# are allowed only inside that function (its first and last lines included).
CARD_MODULES = ("ItemCatalog", "ItemFormulas", "ItemLinks", "ItemSlots", "ItemStats", "ItemCard", "StorageView", "TooltipLines")
MOD_NAMES = [(re.compile(pattern), hook_may) for pattern, hook_may in (
    (r"getActivatedMods", False), (r"AllInfo", False), (r"AutoMindful", False), (r"ShelfAware", False), (r"\bNH_", False),
    (r"NutritionHelper", False), (r"LootSense", False), (r"SecondNature", False), (r"Second Nature", False),
    (r"Shelf Aware", False), (r"NeatInventory", True), (r"NeatUI", True), (r"NInv|Ninv", True), (r"(?<![a-z])ninv", True))]
TOOLTIP_HOOK = ("StorageView", "local function hookTooltip()")
LUA_CLIENT = ROOT / "Contents/mods/LootBox/42/media/lua/client/LootBox"


def card_names_no_mod(evidence: Path) -> dict:
    started = time.monotonic()
    found = []
    for module in CARD_MODULES:
        path = LUA_CLIENT / f"{module}.lua"
        inside = False
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if module == TOOLTIP_HOOK[0] and line.startswith(TOOLTIP_HOOK[1]):
                inside = True
            if any(pattern.search(line) for pattern, hook_may in MOD_NAMES if not (inside and hook_may)):
                found.append(f"{path.relative_to(ROOT)}:{number}: {line.strip()}")
            if inside and line.startswith("end"):
                inside = False
    log = evidence / "card-names-no-mod.log"
    log.write_text("\n".join(found or [f"No other mod is named in {', '.join(CARD_MODULES)} outside the tooltip hook."]) + "\n",
                   encoding="utf-8")
    print(f"card-names-no-mod: {'PASS' if not found else 'FAIL'}", flush=True)
    return {"name": "card-names-no-mod", "passed": not found, "exitCode": 1 if found else 0,
            "elapsedSeconds": round(time.monotonic() - started, 3), "log": str(log)}


# Every text key the card asks the game for must be one the game has. A key is a string given to one of
# the card's text functions, in any quotes or long brackets, or any string that starts like the game's own
# keys; a key built with ".." can only have its prefix checked, which must begin at least one game key. A
# key from another mod's translation files is in neither place. Lua is read by a small lexer so that comments
# are skipped and every kind of string is seen.
TEXT_CALLERS = {"getText", "getTextOrNull", "text", "localized", "readingText", "message"}
KEY_SHAPE = re.compile(r"^[A-Za-z]+_[A-Za-z0-9_]*$")


def lua_tokens(text: str) -> list:
    """Strings, names and the .. operator of Lua source with its line, comments dropped."""
    tokens, i, line = [], 0, 1
    while i < len(text):
        c = text[i]
        if c == "\n":
            line += 1
            i += 1
        elif c.isspace():
            i += 1
        elif text.startswith("--", i):
            long = re.match(r"--\[(=*)\[", text[i:])
            if long:
                end = text.find("]" + long.group(1) + "]", i)
                end = len(text) if end < 0 else end + len(long.group(1)) + 2
                line += text.count("\n", i, end)
                i = end
            else:
                end = text.find("\n", i)
                i = len(text) if end < 0 else end
        elif c in "\"'":
            j, value = i + 1, []
            while j < len(text) and text[j] != c:
                if text[j] == "\\":
                    value.append(text[j + 1:j + 2])
                    j += 2
                else:
                    value.append(text[j])
                    j += 1
            tokens.append(("str", "".join(value), line))
            i = j + 1
        elif c == "[" and re.match(r"\[=*\[", text[i:]):
            equals = re.match(r"\[(=*)\[", text[i:]).group(1)
            start = i + len(equals) + 2
            end = text.find("]" + equals + "]", start)
            end = len(text) if end < 0 else end
            tokens.append(("str", text[start:end], line))
            line += text.count("\n", i, end)
            i = end + len(equals) + 2
        elif text.startswith("..", i):
            tokens.append(("op", "..", line))
            i += 2
        elif c.isalpha() or c == "_":
            j = i
            while j < len(text) and (text[j].isalnum() or text[j] == "_"):
                j += 1
            tokens.append(("name", text[i:j], line))
            i = j
        else:
            tokens.append(("op", c, line))
            i += 1
    return tokens


def card_text_keys(evidence: Path, game: Path) -> dict:
    started = time.monotonic()
    translations = game / "media/lua/shared/Translate/EN"
    keys = set()
    for path in translations.rglob("*"):
        if path.is_file():
            keys.update(re.findall(r'^\s*"([^"]+)"\s*:', path.read_text(encoding="utf-8", errors="replace"), re.M))
    # The game's own families of keys (Tooltip_, IGUI_, ...), not a lone word that happens to start one.
    sizes = {}
    for key in keys:
        sizes[key.split("_")[0]] = sizes.get(key.split("_")[0], 0) + 1
    families = {prefix for prefix, size in sizes.items() if size >= 50}
    missing, unchecked = [], []
    for module in CARD_MODULES:
        path = LUA_CLIENT / f"{module}.lua"
        tokens = lua_tokens(path.read_text(encoding="utf-8"))
        for index, (kind, value, line) in enumerate(tokens):
            if kind != "str":
                continue
            # Any string given to a text function is a key, whether it is called f("x"), f 'x', f "x" or f [[x]];
            # elsewhere only a string that starts like the game's own keys is taken for one.
            before = tokens[index - 2:index]
            called = (index >= 1 and tokens[index - 1][0] == "name" and tokens[index - 1][1] in TEXT_CALLERS) or (
                len(before) == 2 and before[1][:2] == ("op", "(") and before[0][0] == "name" and before[0][1] in TEXT_CALLERS)
            if not called and not (KEY_SHAPE.match(value) and value.split("_")[0] in families):
                continue
            built = index + 1 < len(tokens) and tokens[index + 1][:2] == ("op", "..")
            where = f"{path.relative_to(ROOT)}:{line}: {value}"
            if built:
                unchecked.append(where)
                if not any(known.startswith(value) for known in keys):
                    missing.append(where + " (no game key begins with it)")
            elif value not in keys:
                missing.append(where)
    log = evidence / "card-text-keys.log"
    lines = [f"{len(keys)} game keys read from {translations}"]
    lines += ["MISSING " + entry for entry in missing]
    lines += ["PREFIX (built with .., each begins a game key) " + entry for entry in unchecked]
    log.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"card-text-keys: {'PASS' if not missing else 'FAIL'}", flush=True)
    return {"name": "card-text-keys", "passed": not missing, "exitCode": 1 if missing else 0,
            "elapsedSeconds": round(time.monotonic() - started, 3), "log": str(log)}


def skipped(name: str, reason: str) -> dict:
    """A check that did not run says so, in the output and in the report; it is never a pass."""
    print(f"{name}: SKIPPED ({reason})", flush=True)
    return {"name": name, "status": "skipped", "passed": None, "reason": reason}


def verify(evidence: Path, game: Path | None) -> bool:
    evidence = evidence.expanduser().resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    before = fingerprint()
    build(evidence / "package")
    lua = shutil.which("lua5.1")
    if not lua:
        raise RuntimeError("Install lua5.1 to run portable contracts")
    suites = sorted(path.relative_to(ROOT).as_posix() for path in (ROOT / "tests").rglob("*.lua")
                    if path.parent.name in {"domain", "integration"})
    if not suites:
        raise RuntimeError("No contract suites found")
    checks = [run(evidence, f"lua-{Path(suite).stem}", [lua, suite]) for suite in suites]
    checks.append(card_names_no_mod(evidence))
    if game:
        checks.append(card_text_keys(evidence, game.expanduser().resolve()))
    else:
        checks.append(skipped("card-text-keys", "needs --game, for the game's translation files"))
    native = "not requested"
    if game:
        game = game.expanduser().resolve()
        jar, java = game / "projectzomboid.jar", game / "jre64/bin/java"
        compiler = shutil.which("javac")
        if not jar.is_file() or not java.is_file() or not compiler:
            raise RuntimeError("Native checks need the installed game JAR/JRE and JDK 25 javac")
        with tempfile.TemporaryDirectory(prefix="lootbox-kahlua-") as temporary:
            classes = Path(temporary)
            checks.append(run(evidence, "native-compile", [compiler, "--release", "25", "-cp", str(jar),
                "-d", str(classes), str(ROOT / "tools/KahluaCheck.java"), str(ROOT / "tools/NativeStoreCheck.java")]))
            if checks[-1]["passed"]:
                env = {key: value for key, value in os.environ.items() if key not in {
                    "JAVA_TOOL_OPTIONS", "JDK_JAVA_OPTIONS", "_JAVA_OPTIONS", "JAVA_OPTS", "CLASSPATH", "LD_PRELOAD"}}
                for suite in suites:
                    checks.append(run(evidence, f"native-{Path(suite).stem}", [str(java), "-Xmx512m", "-Djava.awt.headless=true",
                        "-cp", os.pathsep.join((str(classes), str(jar))), "KahluaCheck", str(ROOT), suite], env=env, timeout=300, cwd=game))
                checks.append(run(evidence, "native-store-files", [str(java), "-Xmx512m", "-Djava.awt.headless=true",
                    "-cp", os.pathsep.join((str(classes), str(jar))), "NativeStoreCheck", str(ROOT)], env=env, cwd=game))
        native = "installed interpreter with explicit native-boundary doubles; not a gameplay or multiplayer proof"
    stable = before == fingerprint()
    ran = [check for check in checks if check.get("status") != "skipped"]
    report = {"passed": stable and all(check["passed"] for check in ran), "sourceStable": stable,
              "skipped": [check["name"] for check in checks if check.get("status") == "skipped"],
              "sourceSha256": before, "checks": checks, "nativeScope": native}
    (evidence / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Report: {evidence / 'report.json'}", flush=True)
    return report["passed"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path)
    parser.add_argument("--evidence", type=Path,
                        default=Path.home() / ".local/state/app-verification/LootBox" / time.strftime("verify-%Y%m%d-%H%M%S", time.gmtime()))
    args = parser.parse_args()
    raise SystemExit(0 if verify(args.evidence, args.game) else 1)
