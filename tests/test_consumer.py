from __future__ import annotations

import unittest
from pathlib import Path

class ConsumerTests(unittest.TestCase):
    def test_independent_examples(self) -> None:
        for example in ("PanelExample", "ProviderExample", "CommandExample"):
            self.assertTrue(Path("Examples/Sources", example, "main.swift").is_file(), example)
        self.assertTrue(Path("Examples/Package.swift").is_file())

    def test_protocol_fixtures(self) -> None:
        import json
        for name in ("request", "command"):
            schema = json.loads(Path(f"Schemas/{name}.schema.json").read_text())
            valid = json.loads(Path(f"Fixtures/{name}.json").read_text())
            self.assertEqual(set(valid), set(schema["required"]))
            self.assertFalse(schema["additionalProperties"])
