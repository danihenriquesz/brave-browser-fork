#!/usr/bin/env python3
"""Reject empty, simulator, unrelated, or incomplete archives before publication."""
import plistlib
import struct
import sys
import zipfile


def check_executable(data):
    # This workflow builds a thin arm64 binary. Simulator builds can also be arm64.
    if len(data) < 32:
        raise ValueError("Missing Mach-O header")
    magic, cpu, _, kind, count, size, _, _ = struct.unpack_from("<8I", data)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x0100000C, 2):
        raise ValueError("Expected an arm64 Mach-O executable")
    end = 32 + size
    offset = 32
    if end > len(data):
        raise ValueError("Truncated load commands")
    platform = None
    for _ in range(count):
        if offset + 8 > end:
            raise ValueError("Missing load command")
        cmd, length = struct.unpack_from("<II", data, offset)
        if length < 8 or offset + length > end:
            raise ValueError("Bad load command length")
        if cmd == 0x32:  # LC_BUILD_VERSION
            if length < 24 or platform is not None:
                raise ValueError("Bad build version")
            platform, = struct.unpack_from("<I", data, offset + 8)
        offset += length
    if offset != end or platform != 2:  # PLATFORM_IOS
        raise ValueError("Expected an iOS device executable")


def verify(path):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        root = "Payload/Client.app/"
        if (len(names) != len(set(names)) or archive.testzip()
                or any(".." in n.split("/") or "\\" in n or
                       not (n.startswith(root) or n == "Payload/") for n in names)):
            raise ValueError("Invalid IPA payload")
        info = plistlib.loads(archive.read(root + "Info.plist"))
        if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
            raise ValueError("Expected an iPhoneOS device build")
        if info["CFBundleIdentifier"] != "io.github.danihenriquesz.brave.browser":
            raise ValueError("Wrong bundle identifier")
        if info["CFBundleExecutable"] != "Client" or info["CFBundlePackageType"] != "APPL":
            raise ValueError("Expected the Client application")
        executable = archive.read(root + "Client")
        check_executable(executable)
        for lang in ("pt", "en"):
            if not any(n.endswith("/" + lang + ".lproj/MobileProfiles.strings")
                       and archive.getinfo(n).file_size > 0 for n in names):
                raise ValueError(f"Missing profile resources for {lang}")
        marker = b"BraveMobileProfiles.json"
        if marker not in executable and not any(
                marker in archive.read(n) for n in names if n.endswith(".dylib")):
            raise ValueError("Compiled profile storage code missing")
        print("Verified", info["CFBundleIdentifier"], info["CFBundleShortVersionString"])


if __name__ == "__main__":
    verify(sys.argv[1])
