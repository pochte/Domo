from pathlib import Path
# Folder containing this script (Domo repository root).
ROOT = Path(__file__).resolve().parent
# Text-based files to clean.
TEXT_EXTENSIONS = {
    ".lua", ".py", ".txt", ".md", ".json",
    ".xml", ".html", ".htm", ".css", ".js",
    ".ts", ".yaml", ".yml", ".toml", ".ini",
    ".cfg", ".conf", ".bat", ".cmd", ".ps1",
    ".sh", ".sql", ".csv", ".gitignore",
}
# Directories that should never be processed.
SKIP_DIRS = {
    ".git", ".github", ".vscode", ".idea",
    "__pycache__", ".venv", "venv",
    "node_modules", "build", "dist",
}
def remove_blank_lines(path):
    try:
        original = path.read_bytes()
        text = original.decode("utf-8-sig")
        lines = text.splitlines(keepends=True)
        # Remove completely empty and whitespace-only lines.
        cleaned = "".join(
            line for line in lines
            if line.strip()
        )
        # Restore UTF-8 BOM if the original file had one.
        if original.startswith(b"\xef\xbb\xbf"):
            cleaned = "\ufeff" + cleaned
        updated = cleaned.encode("utf-8")
        if updated != original:
            path.write_bytes(updated)
            print(f"Cleaned: {path.relative_to(ROOT)}")
    except UnicodeDecodeError:
        print(f"Skipped non-UTF8 file: {path.relative_to(ROOT)}")
    except OSError as error:
        print(f"Error: {path} - {error}")
def main():
    print(f"Cleaning repository: {ROOT}")
    print("--------------------------------")
    changed = 0
    for path in ROOT.rglob("*"):
        if not path.is_file():
            continue
        # Skip excluded directories.
        if any(part in SKIP_DIRS for part in path.parts):
            continue
        # Only process recognised text files.
        if path.suffix.lower() not in TEXT_EXTENSIONS:
            continue
        before = path.stat().st_mtime_ns
        remove_blank_lines(path)
        if path.stat().st_mtime_ns != before:
            changed += 1
    print("--------------------------------")
    print(f"Finished! Files changed: {changed}")
if __name__ == "__main__":
    main()
