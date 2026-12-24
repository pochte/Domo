
from pathlib import Path
import argparse
import shutil

# Run from the Domo addon root.
ROOT = Path(__file__).resolve().parent

DUPLICATE_DIRECTORIES = [
    "Logic/Jobs",
    "Logic/Party",
    "Logic/Targeting",
    "Logic/Cleanup",
    "Logic/Crafting",
    "Logic/Bcnm",
    "Logic/Escha",
    "Logic/Abyssea",
]

DUPLICATE_FILES = [
    "Logic.zip",
    "Logic/ZoneLogic/MountLogic.lua",
]

def main():
    parser = argparse.ArgumentParser(
        description="Remove known obsolete Domo duplicate files."
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Actually delete the listed paths."
    )
    args = parser.parse_args()

    print(f"Domo root: {ROOT}")
    print("Mode:", "DELETE" if args.apply else "DRY RUN")
    print()

    targets = DUPLICATE_DIRECTORIES + DUPLICATE_FILES

    for relative_path in targets:
        target = ROOT / relative_path

        # Prevent accidental deletion outside the addon directory.
        if ROOT not in target.resolve().parents:
            print(f"SKIP (unsafe path): {relative_path}")
            continue

        if not target.exists():
            print(f"NOT FOUND: {relative_path}")
            continue

        if target.is_dir():
            print(f"{'DELETE' if args.apply else 'WOULD DELETE'} DIRECTORY: {relative_path}")
            if args.apply:
                shutil.rmtree(target)
        else:
            print(f"{'DELETE' if args.apply else 'WOULD DELETE'} FILE: {relative_path}")
            if args.apply:
                target.unlink()

    print()
    print("Cleanup complete." if args.apply else "Dry run complete. Nothing was deleted.")
    
if __name__ == "__main__":
    main()
