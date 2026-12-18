from __future__ import annotations

import unittest
from pathlib import Path

class GeneratedReleaseTests(unittest.TestCase):
    def test_stamp_exists(self) -> None:
        stamp = Path("packages/workshop-contracts/Sources/WorkshopContracts/WorkshopSDKRelease.swift")
        self.assertTrue(stamp.is_file())
        self.assertRegex(stamp.read_text(), r'interfaceDigest: String = "[a-f0-9]{64}"')

    def test_package_products(self) -> None:
        manifest = Path("Package.swift")
        self.assertTrue(manifest.is_file())
        for product in ("UIBase", "WorkshopTheme", "SPIKernel", "WorkshopContracts", "WorkshopUI",
                        "WorkshopPanels", "WorkshopKit", "WorkshopMCP"):
            self.assertIn(f'.library(name: "{product}", targets: ["{product}"])', manifest.read_text())

from dataclasses import replace
from tools.release import Release

class ReleaseGuardTests(unittest.TestCase):
    def test_metadata(self) -> None:
        release = Release.read()
        for broken in (replace(release, version="next"), replace(release, version="0.07.0"),
                       replace(release, abiEpoch=0), replace(release, modules=release.modules * 2),
                       replace(release, modules=list(reversed(release.modules)))):
            with self.assertRaises(ValueError):
                broken.validate("Swift version 6.1.2")
        for tools in ("unknown", "Swift version 5.9", "Swift version 7.0"):
            with self.assertRaises(ValueError):
                release.validate(tools)
        release.validate("Apple Swift version 6.4.2")

    def test_stale_preview_and_stamp(self) -> None:
        release = Release.read()
        expected = release.generate("f" * 64)
        with self.assertRaisesRegex(ValueError, "stale"):
            release.check(expected)

    def test_breaking_review(self) -> None:
        with self.assertRaisesRegex(ValueError, "review"):
            Release.read().compare("old\n", "new\n", None)
        self.assertEqual(Release.read().compare("old\n", "old\nnew\n", None).removed, [])
