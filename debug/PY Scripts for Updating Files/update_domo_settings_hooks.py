from __future__ import annotations
import os
import re
import shutil
import sys
from pathlib import Path
from datetime import datetime
# ==============================================================================
# Domo Settings Path Updater (one-click runner)
# Updates settings/settings.xml hooks across Domo Lua files, keeps
# settings/BD_setting.xml separate for Battle Distance, creates .bak backups,
# and optionally removes any stale data/settings.xml.
# ==============================================================================
DEFAULT_ADDON_DIR = Path(r"I:\FFXI Windower\addons\Domo")
DELETE_STALE_DATA_SETTINGS = False  # Set True if you want data/settings.xml deleted after backup
def find_addon_dir() -> Path:
    # 1. Explicit CLI arg if dragged/passed
    if len(sys.argv) > 1:
        p = Path(sys.argv[1]).expanduser().resolve()
        if (p / "Domo.lua").exists():
            return p
    # 2. Script location (e.g. inside Domo/ or Domo/tools/)
    here = Path(__file__).resolve().parent
    for cand in (here, here.parent):
        if (cand / "Domo.lua").exists():
            return cand
    # 3. Known Domo path
    if (DEFAULT_ADDON_DIR / "Domo.lua").exists():
        return DEFAULT_ADDON_DIR
    # 4. Current working directory
    cwd = Path.cwd().resolve()
    if (cwd / "Domo.lua").exists():
        return cwd
    raise FileNotFoundError(
        "Could not locate Domo.lua. Run this script from inside Domo/ or pass the Domo path."
    )
def backup_file(path: Path, backup_root: Path) -> None:
    rel = path.relative_to(backup_root.parent)
    dst = backup_root / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, dst)
def patch_text(text: str) -> tuple[str, int]:
    changes = 0
    patterns = [
        # windower.addon_path .. 'data/settings.xml' -> settings/settings.xml
        (
            r"(windower\.addon_path\s*\.\.\s*[\x27\x22])data/settings\.xml([\x27\x22])",
            r"\1settings/settings.xml\2",
        ),
        # 'data/settings.xml' / "data/settings.xml" -> settings/settings.xml
        (
            r"([\x27\x22])data/settings\.xml([\x27\x22])",
            r"\1settings/settings.xml\2",
        ),
        # Backslash variants
        (
            r"(windower\.addon_path\s*\.\.\s*[\x27\x22])data\\settings\.xml([\x27\x22])",
            r"\1settings\\settings.xml\2",
        ),
        (
            r"([\x27\x22])data\\settings\.xml([\x27\x22])",
            r"\1settings\\settings.xml\2",
        ),
        # Windower config.load('data/settings') / config.load('data/settings.xml')
        (
            r"(config\.(?:load|save)\s*\(\s*[\x27\x22])data/settings(\.xml)?([\x27\x22])",
            r"\1settings/settings\2\3",
        ),
    ]
    for pat, repl in patterns:
        new_text, count = re.subn(pat, repl, text)
        if count:
            changes += count
            text = new_text
    return text, changes
def main() -> None:
    addon_dir = find_addon_dir()
    print(f"[Domo Updater] Target addon dir: {addon_dir}")
    settings_dir = addon_dir / "settings"
    settings_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    backup_root = addon_dir / f"_settings_backup_{stamp}"
    # Ensure settings/settings.xml exists if only data/settings.xml exists
    old_data_xml = addon_dir / "data" / "settings.xml"
    new_settings_xml = settings_dir / "settings.xml"
    if old_data_xml.exists() and not new_settings_xml.exists():
        backup_root.mkdir(parents=True, exist_ok=True)
        shutil.copy2(old_data_xml, backup_root / "data" / "settings.xml")
        shutil.copy2(old_data_xml, new_settings_xml)
        print(f"[Domo Updater] Copied data/settings.xml -> settings/settings.xml")
        if DELETE_STALE_DATA_SETTINGS:
            old_data_xml.unlink()
            print("[Domo Updater] Removed stale data/settings.xml")
    elif old_data_xml.exists():
        print("[Domo Updater] Both data/settings.xml and settings/settings.xml exist; leaving data/settings.xml untouched.")
    bd_xml = settings_dir / "BD_setting.xml"
    if bd_xml.exists():
        print(f"[Domo Updater] Preserving separate {bd_xml.relative_to(addon_dir)}")
    # Scan all .lua files (skip backup folders)
    lua_files = [
        p for p in addon_dir.rglob("*.lua")
        if "_settings_backup_" not in p.parts
    ]
    touched_files = 0
    total_replacements = 0
    bd_references = []
    for path in sorted(lua_files):
        raw = path.read_text(encoding="utf-8", errors="replace")
        if "BD_setting.xml" in raw:
            bd_references.append(str(path.relative_to(addon_dir)))
        updated, count = patch_text(raw)
        if count > 0:
            backup_file(path, backup_root)
            path.write_text(updated, encoding="utf-8")
            touched_files += 1
            total_replacements += count
            print(f"  [OK] {path.relative_to(addon_dir)} ({count} replacement(s))")
    # Also check any remaining "data/settings" mentions in Lua/XML for manual review
    remaining = []
    for path in sorted(addon_dir.rglob("*")):
        if not path.is_file() or path.suffix.lower() not in {".lua", ".xml"}:
            continue
        if "_settings_backup_" in path.parts:
            continue
        txt = path.read_text(encoding="utf-8", errors="replace")
        if "data/settings" in txt or "data\\settings" in txt:
            remaining.append(str(path.relative_to(addon_dir)))
    print("\n--- Summary ---")
    print(f"Files updated: {touched_files}")
    print(f"Total replacements: {total_replacements}")
    if backup_root.exists():
        print(f"Backups saved to: {backup_root}")
    if bd_references:
        print("Files referencing BD_setting.xml (kept separate):")
        for r in bd_references:
            print(f"  - {r}")
    if remaining:
        print("Remaining data/settings references to review manually:")
        for r in remaining:
            print(f"  - {r}")
    # Pause if launched by double-clicking on Windows
    if os.name == "nt" and "PROMPT" not in os.environ:
        input("\nPress Enter to exit...")
if __name__ == "__main__":
    main()
