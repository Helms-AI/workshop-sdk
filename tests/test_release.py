from __future__ import annotations

import unittest
from pathlib import Path

class GeneratedReleaseTests(unittest.TestCase):
    def test_stamp_exists(self) -> None:
        stamp = Path("packages/workshop-contracts/Sources/WorkshopContracts/WorkshopSDKRelease.swift")
        self.assertTrue(stamp.is_file())
        import hashlib
        self.assertRegex(stamp.read_text(), r'sdkInterfaceSHA256: "[a-f0-9]{64}"')
        self.assertIn('interfaceDigest: String = stamp.sdkInterfaceSHA256', stamp.read_text())
        self.assertIn(hashlib.sha256(Path("API.txt").read_bytes()).hexdigest(), stamp.read_text())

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

class PatchReleaseTests(unittest.TestCase):
    def test_examples_and_build_stamp_follow_patch_versions(self) -> None:
        release = replace(Release.read(), version="1.2.3")
        files = release.generate("a" * 64)
        self.assertIn(Path("README.md"), files.keys())
        self.assertIn('exact: "1.2.3"', files[Path("README.md")])
        stamp = files[Path("packages/workshop-contracts/Sources/WorkshopContracts/WorkshopSDKRelease.swift")]
        self.assertIn('sdkVersion: "1.2.3"', stamp)
        self.assertIn(f'sdkAbiEpoch: {release.abiEpoch}', stamp)
        self.assertIn('sdkInterfaceSHA256: "' + "a" * 64 + '"', stamp)

class BindingProductTests(unittest.TestCase):
    def test_bindings_are_an_optional_overlay(self) -> None:
        definition = Release.read()
        graph = {module.name: module.dependencies for module in definition.modules}
        self.assertEqual(graph.get("WorkshopBindings"), ["WorkshopManifest", "WorkshopContracts"])
        self.assertEqual(graph["WorkshopManifest"], [])
        self.assertNotIn("WorkshopBindings", graph["WorkshopContracts"])
        self.assertIn('.library(name: "WorkshopBindings", targets: ["WorkshopBindings"])', definition.manifest())
