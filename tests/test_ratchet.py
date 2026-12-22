from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from tools import ratchet
from fractions import Fraction

class CoverageTests(unittest.TestCase):
    def test_gate_uses_exact_fractions(self) -> None:
        self.assertEqual(ratchet.target(Fraction(19,20),100), Fraction(19,20))
        self.assertEqual(ratchet.target(Fraction(1,2),100), Fraction(101,200))
        self.assertEqual(ratchet.target(Fraction(1,2),20000), Fraction(1001,2000))
        self.assertEqual(ratchet.target(Fraction(9499,10000),100), Fraction(19,20))

    def test_changed_lines(self) -> None:
        diff = "+++ b/packages/a/Sources/A/F.swift\n@@ -5,0 +6,2 @@\n+x\n+y\n@@ -9 +11 @@\n-a\n+b"
        self.assertEqual(ratchet.changed(diff), {"packages/a/Sources/A/F.swift": {6,7,11}})

    def test_not_measured(self) -> None:
        self.assertIsNone(ratchet.Count(0,0).ratio)

    def test_file_without_llvm_entries_costs_lines(self) -> None:
        self.assertEqual(ratchet.uninstrumented("public enum A {\n    static let version = 1\n}\n"),
                         ratchet.Count(0, 3))

    def test_first_diff_gate(self) -> None:
        with self.assertRaises(ValueError):
            ratchet.enforce_patch("functions", ratchet.Count(8999,10000))
        ratchet.enforce_patch("lines", ratchet.Count(9,10))

    def test_names_functions_that_no_test_reaches(self) -> None:
        def record(count: int, start: int, file: str = "packages/a/Sources/A/F.swift") -> dict[str, object]:
            return {"count": count, "filenames": [str(Path.cwd() / file)], "regions": [[start, 5, start + 5, 6, count, 0, 0, 0]]}
        # A generic function has one record per use. One hit covers it.
        functions = [record(0, 10), record(0, 20), record(3, 20), record(1, 30), record(0, 40, "packages/a/Tests/T.swift")]
        with tempfile.TemporaryDirectory() as folder:
            report = Path(folder) / "all.json"
            report.write_text(json.dumps({"data": [{"functions": functions}]}))
            self.assertEqual(ratchet.uncovered(report), ["packages/a/Sources/A/F.swift:10-15"])

    def test_tag_never_lowers_baseline(self) -> None:
        with self.assertRaises(ValueError):
            ratchet.enforce_baseline("lines", ratchet.Count(90,100), Fraction(91,100), False)
        ratchet.enforce_baseline("lines", ratchet.Count(90,100), Fraction(90,100), False)
        with self.assertRaises(ValueError):
            ratchet.enforce_baseline("lines", ratchet.Count(90,100), Fraction(90,100), True)
