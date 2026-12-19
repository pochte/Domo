from __future__ import annotations
import os
import shutil
import sys
from datetime import datetime
from pathlib import Path
# ==============================================================================
# Domo Settings Migrator (for end users)
# Moves settings.xml from old locations (data/settings.xml or addon root)
# into settings/settings.xml, backing up first and never overwriting an
# existing settings/settings.xml unless OVERWRITE = True.
# ==============================================================================
DEFAULT_ADDON_DIR = Path(r"I:\FFXI Windower\addons\Domo")
OVERWRITE = False
REMOVE_OLD_FILES = True  # Set False to copy instead of move
def find_addon_dir() -> Path:
    if len(sys.argv) > 1:
        p = Path(sys.argv[1]).expanduser().resolve()
        if (p / "Domo.lua").exists() or (p / "data").exists() or (p / "settings").exists():
            return p
    here = Path(__file__).resolve().parent
    for cand in (here, here.parent):
        if (cand / "Domo.lua").exists():
            return cand
    if (DEFAULT_ADDON_DIR / "Domo.lua").exists():
        return DEFAULT_ADDON_DIR
    cwd = Path.cwd().resolve()
    if (cwd / "Domo.lua").exists():
        return cwd
    raise FileNotFoundError(
        "Could not find Domo folder. Put this script inside Domo/ or drag your Domo folder onto it."
    )
def main() -> None:
    addon_dir = find_addon_dir()
    settings_dir = addon_dir / "settings"
    settings_dir.mkdir(parents=True, exist_ok=True)
    dst = settings_dir / "settings.xml"
    candidates = [
        addon_dir / "data" / "settings.xml",
        addon_dir / "settings.xml",
    ]
    src = next((p for p in candidates if p.exists()), None)
    if not src:
        print(f"[Domo Migrator] No old settings.xml found in {addon_dir / 'data'} or {addon_dir}.")
        if dst.exists():
            print(f"[Domo Migrator] Already in place: {dst}")
        if os.name == "nt" and "PROMPT" not in os.environ:
            input("\nPress Enter to exit...")
        return
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    backup_dir = addon_dir / f"_settings_migrate_backup_{stamp}"
    backup_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, backup_dir / "settings.xml")
    if dst.exists() and not OVERWRITE:
        print(f"[Domo Migrator] {dst} already exists; backed up {src} to {backup_dir} and left destination untouched.")
    else:
        if dst.exists():
            shutil.copy2(dst, backup_dir / "settings_prev.xml")
        shutil.copy2(src, dst)
        if REMOVE_OLD_FILES:
            src.unlink()
            print(f"[Domo Migrator] Moved {src} -> {dst}")
        else:
            print(f"[Domo Migrator] Copied {src} -> {dst}")
    print(f"[Domo Migrator] Backup saved to: {backup_dir}")
    if os.name == "nt" and "PROMPT" not in os.environ:
        input("\nPress Enter to exit...")
if __name__ == "__main__":
    main()
