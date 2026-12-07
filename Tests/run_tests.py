#!/usr/bin/env python3
"""
Runner dei test: carica il .toc dell'addon (esattamente come il client 3.3.5a),
poi esegue gli scenari Lua in Tests/scenarios/*.lua.

Ogni scenario è un file Lua che riceve la tabella `T` (helper di test):
    T.check(cond, "descrizione")
    T.equal(a, b, "descrizione")
    T.contains(haystack, needle, "descrizione")
    T.chat_after(n)          -> ultimi n messaggi di chat (string)
    T.clear_chat()
    T.roll(value)            -> emette un CHAT_MSG_SYSTEM come farebbe il server
    T.roll_by(name, value)   -> idem, a nome di un altro giocatore
    T.player_roll(value)     -> idem, a nome del dealer locale
    T.start()                -> ADDON_LOADED + PLAYER_LOGIN
    T.slash("/wgg ...")
    T.click(frame)           -> esegue OnClick (supporta button.label.__text)

Uso:
    python3 Tests/run_tests.py [-v]
"""
from __future__ import annotations

import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import wow335_mock as mock  # noqa: E402

def find_toc(root: str) -> str:
    """Il client 3.3.5 accetta SOLO un .toc con lo stesso nome della cartella.

    Cerchiamo <cartella>.toc, ma accettiamo anche un .toc qualsiasi per non
    bloccare i test su un checkout con nome diverso.
    """
    folder = os.path.basename(os.path.abspath(root))
    exact = os.path.join(root, folder + ".toc")
    if os.path.isfile(exact):
        return exact
    candidates = sorted(n for n in os.listdir(root) if n.lower().endswith(".toc"))
    if not candidates:
        raise SystemExit("ERRORE: nessun file .toc nella cartella dell'addon.")
    return os.path.join(root, candidates[0])


TOC = find_toc(ROOT)

LUA_HARNESS = r"""
T = {}
T.failures = 0
T.checks = 0

function T.check(cond, msg)
    T.checks = T.checks + 1
    if not cond then
        T.failures = T.failures + 1
        print("    [FAIL] " .. tostring(msg))
    end
end

function T.equal(a, b, msg)
    T.check(a == b, tostring(msg) .. " (atteso " .. tostring(b) .. ", ottenuto " .. tostring(a) .. ")")
end

function T.near(a, b, eps, msg)
    eps = eps or 0.0001
    T.check(type(a) == "number" and math.abs(a - b) <= eps,
        tostring(msg) .. " (atteso " .. tostring(b) .. ", ottenuto " .. tostring(a) .. ")")
end

function T.contains(haystack, needle, msg)
    T.check(type(haystack) == "string" and string.find(haystack, needle, 1, true) ~= nil,
        tostring(msg) .. " (manca '" .. tostring(needle) .. "' in '" .. tostring(haystack) .. "')")
end

function T.not_contains(haystack, needle, msg)
    T.check(type(haystack) == "string" and string.find(haystack, needle, 1, true) == nil,
        tostring(msg) .. " (trovato '" .. tostring(needle) .. "' in '" .. tostring(haystack) .. "')")
end

function T.chat_count()
    return #MOCK.chat
end

function T.chat_after(n)
    local out = {}
    for i = n + 1, #MOCK.chat do
        out[#out + 1] = MOCK.chat[i].text
    end
    return out
end

function T.chat_text(from)
    local out = {}
    for i = from or 1, #MOCK.chat do out[#out + 1] = MOCK.chat[i].text end
    return table.concat(out, "\n")
end

function T.clear_chat()
    for i = #MOCK.chat, 1, -1 do table.remove(MOCK.chat, i) end
end

function T.clear_errors()
    for i = #MOCK.errors, 1, -1 do table.remove(MOCK.errors, i) end
end

function T.errors_text()
    local out = {}
    for i = 1, #MOCK.errors do
        out[#out + 1] = tostring(MOCK.errors[i].error)
    end
    return table.concat(out, "\n")
end

function T.start()
    MOCK.loggedIn = true
    MOCK.Fire("ADDON_LOADED", "WoWGoldGambler")
    MOCK.Fire("PLAYER_LOGIN")
end

function T.roll_by(name, value)
    local msg = string.format(RANDOM_ROLL_RESULT, name, value, 1, 100)
    MOCK.Fire("CHAT_MSG_SYSTEM", msg, "", "", "", name, "", 0, 0, "", 0, 0, nil, false, nil)
end

function T.roll_range(name, value, lo, hi)
    local msg = string.format(RANDOM_ROLL_RESULT, name, value, lo, hi)
    MOCK.Fire("CHAT_MSG_SYSTEM", msg, "", "", "", name, "", 0, 0, "", 0, 0, nil, false, nil)
end

function T.system(text)
    MOCK.Fire("CHAT_MSG_SYSTEM", text, "", "", "", "", "", 0, 0, "", 0, 0, nil, false, nil)
end

function T.player_roll(value)
    T.roll_by(MOCK.player, value)
end

function T.roll(value)
    RandomRoll(1, value)
end

function T.say(sender, text)
    local event = MOCK.groupChatEvent or "CHAT_MSG_PARTY"
    MOCK.Fire(event, text, sender, "", "", sender, "", 0, 0, "", 0, 0, nil, false, nil)
end

function T.channel(text)
    local event = MOCK.groupChatEvent or "CHAT_MSG_PARTY"
    MOCK.Fire(event, text, MOCK.player, "", "", MOCK.player, "", 0, 0, "", 0, 0, nil, false, nil)
end

function T.slash(cmd)
    local ok, err = MOCK.Slash(cmd)
    T.check(ok, "slash fallito: " .. tostring(cmd) .. " -> " .. tostring(err))
    return err
end

function T.click(btn)
    local fn = btn and btn.__scripts and btn.__scripts["OnClick"]
    if not fn then error("T.click: nessun OnClick", 2) end
    fn(btn, "LeftButton")
end

function T.label(btn)
    return btn and btn.label and btn.label:GetText() or nil
end

function T.addon()
    return WoWGoldGambler
end
"""


def _inject_addon_name(lua, folder: str) -> None:
    """Il client passa il nome della cartella come primo argomento ai file
    dell'addon (`local ADDON_NAME, WGG = ...`). Il mock deve fare lo stesso."""
    lua.globals().ADDON_NAME = folder


def read_toc_files(toc_path: str) -> list[str]:
    """Legge le righe del .toc come fa il client (solo lista file)."""
    files = []
    with open(toc_path, "r", encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.strip().replace("\\", "/")
            if not line or line.startswith("#"):
                continue
            files.append(line)
    return files


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("-v", "--verbose", action="store_true")
    args = ap.parse_args()

    folder = os.path.basename(os.path.abspath(ROOT))
    toc_name = os.path.basename(TOC)
    if toc_name != folder + ".toc":
        print(f"ATTENZIONE: il .toc si chiama '{toc_name}' ma la cartella e' '{folder}'.")
        print(f"            Il client 3.3.5 vedra' l'addon come '{folder}' e cercherà '{folder}.toc'.")
        print(f"            Rinomina il file in '{folder}.toc' prima di installarlo.")

    files = read_toc_files(TOC)
    print(f"Carico {len(files)} file dal .toc")

    L = mock.build_lua()
    L.execute("WoWGoldGambler = WoWGoldGambler or {}")
    _inject_addon_name(L, folder)
    L.execute(LUA_HARNESS)

    failed = []
    for rel in files:
        path = os.path.join(ROOT, rel)
        if not os.path.isfile(path):
            print(f"  MANCA {rel}")
            failed.append(rel)
            continue
        try:
            mock.load_file(L, path)
        except Exception as exc:  # noqa: BLE001
            first = str(exc).splitlines()[0] if str(exc) else "errore"
            print(f"  FAIL  {rel}\n        {first[:300]}")
            failed.append(rel)

    if failed:
        print(f"\n{len(failed)} file non caricati. Interrompo.")
        return 1

    scenarios_dir = os.path.join(HERE, "scenarios")
    names = sorted(n for n in os.listdir(scenarios_dir) if n.endswith(".lua"))

    total_failures = 0
    for name in names:
        path = os.path.join(scenarios_dir, name)
        print(f"\n--- {name} ---")
        # ogni scenario parte da un client pulito
        L = mock.build_lua()
        L.execute(LUA_HARNESS)
        L.execute("WoWGoldGambler = WoWGoldGambler or {}")
        _inject_addon_name(L, folder)
        for rel in files:
            mock.load_file(L, os.path.join(ROOT, rel))
        try:
            mock.load_file(L, path)
        except Exception as exc:  # noqa: BLE001
            msg = str(exc).splitlines()[0] if str(exc) else "errore"
            print(f"  ECCEZIONE: {msg[:400]}")
            total_failures += 1
            continue

        checks = L.eval("T.checks")
        failures = L.eval("T.failures")
        runtime = L.eval("T.errors_text()")
        total_failures += failures
        print(f"  {checks} controlli, {failures} falliti")
        if runtime and runtime.strip():
            print("  ERRORI A RUNTIME:")
            print("    " + runtime.replace("\n", "\n    ")[:4000])
            total_failures += 1
        if args.verbose:
            chat = L.eval("T.chat_text(1)")
            if chat:
                print("  CHAT:\n    " + chat.replace("\n", "\n    ")[:4000])

    print()
    if total_failures:
        print(f"FALLITO: {total_failures} problemi")
        return 1
    print("TUTTI I TEST PASSANO")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
