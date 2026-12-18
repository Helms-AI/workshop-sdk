from __future__ import annotations

import unittest
from pathlib import Path

from tools import release

class IsolationTests(unittest.TestCase):
    def test_rejects_ambient_access(self) -> None:
        for source in ("URLSession.shared", "ProcessInfo.processInfo.environment", "NSWorkspace.shared",
                       "FileManager.default", "UserDefaults.standard", "NSXPCConnection(", "import Network",
                       "Process()", "import Security", "DistributedNotificationCenter.default()",
                       ".package(path: \"../../private\")", "dlopen(", "FileHandle.standardInput"):
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, 'forbidden'):
                release.audit(Path("Sources/Example.swift"), source)

    def test_allows_data(self) -> None:
        release.audit(Path("Sources/Example.swift"), 'struct Example { let value: Int }')
