#!/usr/bin/env python3
"""
Cleanup script for Domo BCNM/RemFarm migration.
Removes stale files from the old nested RemFarm/ subfolder and any leftover
Remtail/Remtale duplicates under Logic/ZoneLogic/Bcnm/ or I:\FFXI Windower\addons\Domo\.
"""
import argparse
import shutil
from pathlib import Path

STALE_REL_PATHS = [
    Path("Logic/ZoneLogic/Bcnm/RemFarm"),
    Path("Logic/ZoneLogic/Bcnm/Remfarm.lua"),
    Path("Logic/ZoneLogic/Bcnm/Remtail.lua"),
    Path("Logic/ZoneLogic/Bcnm/Remtale.lua"),
    Path("Logic/ZoneLogic/RemFarm"),
]

def main():
    parser = argparse.ArgumentParser(description="Remove old RemFarm/Remtale paths in Domo.")
    parser.add_argument(
        "root",
        nargs="?",
        default=r"I:\FFXI Windower\addons\Domo",
        help="Path to the Domo addon folder",
    )
    parser.add_argument("--apply", action="store_true", help="Actually delete files/folders")
    args = parser.parse_args()

    root = Path(args.root)
    if not root.exists():
        print(f"[skip] Root does not exist: {root}")
        return

    found = []
    for rel in STALE_REL_PATHS:
        target = root / rel
        if target.exists():
            found.append(target)

    # Also catch any case-insensitive remtail/remtale leftovers directly in Bcnm
    bcnm_dir = root / "Logic/ZoneLogic/Bcnm"
    if bcnm_dir.exists():
        for p in bcnm_dir.iterdir():
            name_l = p.name.lower()
            if ("remtail" in name_l or "remtale" in name_l) and p not in found:
                found.append(p)

    if not found:
        print("No stale RemFarm/Remtale paths found.")
        return

    for p in found:
        kind = "DIR " if p.is_dir() else "FILE"
        if args.apply:
            if p.is_dir():
                shutil.rmtree(p)
            else:
                p.unlink()
            print(f"[deleted {kind}] {p}")
        else:
            print(f"[dry-run {kind}] {p}")

    if not args.apply:
        print("Dry run only. Re-run with --apply to delete.")

if __name__ == "__main__":
    main()
