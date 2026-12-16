#!/usr/bin/env python3
"""Reject empty, simulator, unrelated, or incomplete archives before publication."""
import plistlib
import sys
import zipfile


def verify(path):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        root = "Payload/Client.app/"
        if archive.testzip() or not all(n.startswith(root) or n == "Payload/" for n in names):
            raise ValueError("Invalid IPA payload")
        info = plistlib.loads(archive.read(root + "Info.plist"))
        if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
            raise ValueError("Expected an iPhoneOS device build")
        if info["CFBundleIdentifier"] != "io.github.danihenriquesz.brave.browser":
            raise ValueError("Wrong bundle identifier")
        executable = root + info["CFBundleExecutable"]
        if archive.getinfo(executable).file_size == 0:
            raise ValueError("Empty app binary")
        for lang in ("pt", "en"):
            if not any(n.endswith("/" + lang + ".lproj/MobileProfiles.strings") for n in names):
                raise ValueError(f"Missing profile resources for {lang}")
        if not any(b"BraveMobileProfiles.json" in archive.read(n)
                   for n in names if n == executable or n.endswith(".dylib")):
            raise ValueError("Compiled profile storage code missing")
        print("Verified", info["CFBundleIdentifier"], info["CFBundleShortVersionString"])


if __name__ == "__main__":
    verify(sys.argv[1])
