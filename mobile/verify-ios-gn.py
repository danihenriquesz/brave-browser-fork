#!/usr/bin/env python3
"""Check the generated iOS framework link before starting the full build."""

import re
import sys
from pathlib import Path


def verify(output_dir: Path) -> None:
    ninja_dir = output_dir / "obj" / "brave" / "ios"
    if not ninja_dir.is_dir():
        raise ValueError(f"Missing generated iOS build directory: {ninja_dir}")

    target = "obj/brave/ios/PartitionAllocSupport"
    found = []
    for path in ninja_dir.rglob("*.ninja"):
        contents = re.sub(r"\$\r?\n[ \t]*", "", path.read_text())
        for line in contents.splitlines():
            if not line.startswith("build "):
                continue
            outputs = line[6:].partition(":")[0].split()
            if target not in [item.removeprefix("./") for item in outputs]:
                continue
            found.append((path, outputs))

    if not found:
        raise ValueError("PartitionAllocSupport link rule was not found")
    for path, outputs in found:
        if any(output.endswith(".unstripped") for output in outputs):
            raise ValueError(f"Unexpected unstripped output in {path}")
    print("iOS GN preflight passed: framework link has no missing unstripped output", flush=True)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: verify-ios-gn.py <gn-output-directory>")
    try:
        verify(Path(sys.argv[1]))
    except (OSError, ValueError) as error:
        raise SystemExit(f"iOS GN preflight failed: {error}") from error
