from __future__ import annotations

import unittest
from pathlib import Path

from tools.release import Release, audit

class ManifestTests(unittest.TestCase):
    def test_root_products(self) -> None:
        manifest = Release.read().manifest()
        self.assertIn('.library(name: "WorkshopManifest"', manifest)
        self.assertIn('.executable(name: "workshop-manifest", targets: ["ManifestCLI"])', manifest)
        self.assertIn('resources: [.copy("Fixtures")]', manifest)

    def test_offline_signing_boundary(self) -> None:
        entry = Path("packages/workshop-manifest/Sources/ManifestCLI/main.swift")
        audit(entry, "try FileHandle.standardInput.read(upToCount: 33) ?? Data()")
        for access in ("URLSession.shared", "FileHandle.standardInput.readToEnd()", "ProcessInfo.processInfo.environment"):
            with self.assertRaises(ValueError):
                audit(entry, access)

    def test_staging(self) -> None:
        file = Path("packages/workshop-manifest/Sources/WorkshopManifest/ManifestCommand.swift")
        audit(file, "let manager = FileManager.default")
        with self.assertRaises(ValueError):
            audit(file, "FileManager.default.homeDirectoryForCurrentUser")

    def test_cli_conformance_joins_library_coverage(self) -> None:
        script = Path("tools/verify.sh").read_text()
        self.assertIn("llvm-profdata merge", script)
        self.assertIn("llvm-cov export", script)
        self.assertIn("workshop-manifest", script)
