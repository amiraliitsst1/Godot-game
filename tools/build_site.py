#!/usr/bin/env python3
"""Builds the Liquid Glass website and refreshes the hosted project zip.

Run from the project root:  python3 tools/build_site.py
Output goes to site-dist/ (manifest: freebuff-site.json at the root).
The zip is always rebuilt from the current main branch files, so the site
always offers the latest project.
"""
import hashlib
import json
import shutil
import subprocess
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WEBSITE = ROOT / "website"
DIST = ROOT / "site-dist"
PUBLIC = DIST / "public"
ZIP_NAME = "Lai-Keshi.zip"

# Screenshots shown on the site (source png -> jpg name).
SCREENSHOTS = [
    ("camera_default.png", "camera_default.jpg"),
    ("camera_side.png", "camera_side.jpg"),
    ("camera_front.png", "camera_front.jpg"),
    ("camera_high.png", "camera_high.jpg"),
    ("merged_menu.png", "merged_menu.jpg"),
    ("merged_crash.png", "merged_crash.jpg"),
    ("merged_damage.png", "merged_damage.jpg"),
    ("merged_settings.png", "merged_settings.jpg"),
]

# The zip contains the complete repository (all tracked files and new files),
# except .git, .godot cache and the generated site-dist folder.
ZIP_SKIP_PARTS = {".git", ".godot", "site-dist"}


def git_value(*args: str, fallback: str) -> str:
    try:
        out = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True)
        return out.stdout.strip() or fallback
    except Exception:
        return fallback


def make_images() -> None:
    img_dir = WEBSITE / "img"
    img_dir.mkdir(parents=True, exist_ok=True)
    for src_name, dst_name in SCREENSHOTS:
        src = ROOT / "screenshots" / src_name
        if not src.exists():
            print("WARN: missing screenshot", src_name)
            continue
        img = Image.open(src).convert("RGB")
        img.thumbnail((1280, 720), Image.LANCZOS)
        img.save(img_dir / dst_name, "JPEG", quality=82, optimize=True, progressive=True)


def copy_site() -> None:
    if PUBLIC.exists():
        shutil.rmtree(PUBLIC)
    (PUBLIC / "download").mkdir(parents=True, exist_ok=True)
    shutil.copytree(WEBSITE, PUBLIC, dirs_exist_ok=True,
                    ignore=shutil.ignore_patterns(".*", "__pycache__"))
    (DIST / "worker.js").write_text((WEBSITE / "worker.js").read_text(encoding="utf-8"), encoding="utf-8")


def build_zip() -> dict:
    target = PUBLIC / "download" / "lai-keshi.zip"
    files: list[tuple[Path, str]] = []
    out = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "-z"], cwd=ROOT,
                         capture_output=True, text=True, check=True).stdout
    for rel in sorted(set(p for p in out.split("\0") if p)):
        path = ROOT / rel
        if not path.is_file():
            continue
        if any(part in ZIP_SKIP_PARTS for part in path.parts):
            continue
        files.append((path, rel))

    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for path, arc in files:
            zf.write(path, f"Lai-Keshi/{arc}")

    data = target.read_bytes()
    sha = hashlib.sha256(data).hexdigest()
    # Site files are limited to 25 MiB each, so the full zip is stored as
    # ordered chunks and the worker streams them as one download.
    parts_dir = PUBLIC / "download" / "parts"
    parts_dir.mkdir(parents=True, exist_ok=True)
    chunk = 20 * 1024 * 1024
    total_parts = 0
    for start in range(0, len(data), chunk):
        total_parts += 1
        (parts_dir / ("part-%02d.bin" % total_parts)).write_bytes(data[start:start + chunk])
    target.unlink(missing_ok=True)
    commit = git_value("rev-parse", "--short", "HEAD", fallback="main")
    info = {
        "name": ZIP_NAME,
        "file": "download/lai-keshi.zip",
        "size": len(data),
        "date": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
        "commit": commit,
        "sha256": sha,
        "files": len(files),
        "parts": total_parts,
    }
    (PUBLIC / "download.json").write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding="utf-8")
    return info


def main() -> int:
    make_images()
    copy_site()
    info = build_zip()
    print(f"Built site in {PUBLIC}")
    print(f"Zip: {info['name']}  {info['size'] / (1024 * 1024):.1f} MB  files={info['files']}  commit={info['commit']}  sha256={info['sha256'][:12]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
