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

# Files and folders included in the downloadable project zip.
ZIP_FILES = [
    "project.godot",
    "icon.svg",
    "icon.svg.import",
    "README.md",
    "Sedaaye Manba Egzoz Beloochi _ 8 _ 128.mp3",
    "Sedaaye Manba Egzoz Beloochi _ 8 _ 128.mp3.import",
]
ZIP_DIRS = ["assets", "scenes", "scripts", "shaders", "tools"]
ZIP_SKIP_DIRS = {"__pycache__"}
ZIP_SKIP_SUFFIXES = {".pyc", ".tmp"}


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
    for name in ZIP_FILES:
        path = ROOT / name
        if path.is_file():
            files.append((path, name))
    for folder in ZIP_DIRS:
        base = ROOT / folder
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*")):
            if not path.is_file():
                continue
            if any(part in ZIP_SKIP_DIRS for part in path.parts):
                continue
            if path.suffix in ZIP_SKIP_SUFFIXES:
                continue
            files.append((path, str(path.relative_to(ROOT))))

    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for path, arc in files:
            zf.write(path, f"Lai-Keshi/{arc}")

    data = target.read_bytes()
    sha = hashlib.sha256(data).hexdigest()
    commit = git_value("rev-parse", "--short", "HEAD", fallback="main")
    info = {
        "name": ZIP_NAME,
        "file": "download/lai-keshi.zip",
        "size": len(data),
        "date": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
        "commit": commit,
        "sha256": sha,
        "files": len(files),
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
