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

    def test_worker_does_not_traverse_toolchain_mounts(self) -> None:
        for runner in ("isolated.sh", "remote.sh"):
            script = Path("tools", runner).read_text()
            self.assertNotIn("rm -rf", script)
            self.assertIn("cleanup.sh", script)

    def test_log_capture_preserves_an_uninterrupted_summary(self) -> None:
        # A redirected SwiftPM file can have its success summary overwritten
        # by a parent-driver warning. Pipe through a single writer instead.
        script = Path("tools/verify.sh").read_text()
        self.assertIn("2>&1 | tee", script)
        self.assertIn("pipefail", script)

    def test_parallel_profiles_use_atomic_counters(self) -> None:
        flags = Path("tools/verify.sh").read_text()
        self.assertIn("-Xswiftc -Xllvm -Xswiftc -instrprof-atomic-counter-update-all", flags)

    def test_aggregate_profiles_use_serial_test_execution(self) -> None:
        script = Path("tools/verify.sh").read_text()
        self.assertIn("run_tests . --no-parallel", script)
        self.assertIn('swift test "${flags[@]}" "$@"', script)
        self.assertIn('run_tests "packages/$name"\n', script)

    def test_archive_exercises_independent_binding_consumer(self) -> None:
        script = Path("tools/verify.sh").read_text()
        self.assertIn("--package-path Examples/Bindings", script)
        self.assertIn("BindingsExample", script)
        self.assertIn('package: "workshop-sdk"', Path("Examples/Bindings/Package.swift").read_text())
