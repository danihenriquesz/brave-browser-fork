#!/usr/bin/env python3
"""Materialize the fork's mobile changes in a pinned Brave Core checkout."""
import argparse
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
REVISION = "03c4b056fda42cc0dec548f96dc54c5a807ae554"


def prepare(core, platform):
    if not core.exists():
        core.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "clone", "--depth=1", "--single-branch", "--branch",
                        "v1.103.44", "https://github.com/brave/brave-core.git", core], check=True)

    def git(*args):
        return subprocess.check_output(["git", "-C", core, *args], text=True).strip()

    if git("rev-parse", "HEAD") != REVISION:
        raise SystemExit(f"Expected Brave Core {REVISION} in {core}")
    patch = HERE / "patches" / (platform + ".patch")
    git("apply", "--check", patch)
    files = []
    for source in sorted((HERE / "overlay" / platform).rglob("*")):
        if not source.is_file():
            continue
        dest = core / source.relative_to(HERE / "overlay")
        if dest.exists():
            raise SystemExit(f"Refusing to overwrite {dest}")
        files.append((source, dest))
    for source in sorted((HERE / "chromium-patches" / platform).glob("*.patch")):
        dest = core / "patches" / source.name
        if dest.exists():
            raise SystemExit(f"Refusing to overwrite {dest}")
        files.append((source, dest))
    if not files:
        raise SystemExit(f"No {platform} sources found")
    git("apply", patch)
    for source, dest in files:
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, dest)
    git("diff", "--check")
    print(f"Prepared {platform} at {core} on {REVISION}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=("ios", "android"))
    parser.add_argument("core", type=Path, help="Path ending in src/brave")
    args = parser.parse_args()
    prepare(args.core.resolve(), args.platform)
