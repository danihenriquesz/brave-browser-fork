"""Exercise the release checks using in-memory fixtures only."""
import io
from pathlib import Path
import plistlib
import runpy
import struct
import unittest
from zipfile import ZipFile

verify = runpy.run_path(str(Path(__file__).resolve().parents[1] / "verify-ipa.py"))["verify"]


def fixture(platform=2, marker=True, locale=True, extra=None, cpu=0x0100000C):
    data = io.BytesIO()
    root = "Payload/Client.app/"
    header = struct.pack("<8I", 0xFEEDFACF, cpu, 0, 2, 1, 24, 0, 0)
    build = struct.pack("<6I", 0x32, 24, platform, 0, 0, 0)
    info = dict(CFBundleSupportedPlatforms=["iPhoneOS"], CFBundleExecutable="Client",
                CFBundlePackageType="APPL", CFBundleShortVersionString="test",
                CFBundleIdentifier="io.github.danihenriquesz.brave.browser")
    with ZipFile(data, "w") as archive:
        archive.writestr(root + "Info.plist", plistlib.dumps(info))
        archive.writestr(root + "Client", header + build + (b"BraveMobileProfiles.json" if marker else b""))
        archive.writestr(root + "en.lproj/MobileProfiles.strings", b'"title" = "Profiles";')
        if locale:
            archive.writestr(root + "pt.lproj/MobileProfiles.strings", b'"title" = "Perfis";')
        if extra:
            archive.writestr(extra, b"unexpected")
    return data


class ReleaseChecks(unittest.TestCase):
    def test_device_header(self):
        verify(fixture())

    def test_invalid_packages(self):
        for args in [dict(platform=7), dict(cpu=0x01000007), dict(marker=False),
                     dict(locale=False), dict(extra="Other.apk"),
                     dict(extra="Payload/Client.app/../Other.app/file")]:
            with self.subTest(**args), self.assertRaises(ValueError):
                verify(fixture(**args))


if __name__ == "__main__":
    unittest.main()
