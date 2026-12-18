from __future__ import annotations

import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from tools import release

class ArtifactTests(unittest.TestCase):
    def test_surface(self) -> None:
        sample = {"symbols":[{"pathComponents":["Example","value"],"declarationFragments":[
            {"spelling":"var "},{"spelling":"value: Int"}],"location":{"uri":"file:///private/example.swift"}}]}
        import json
        self.assertEqual(release.surface("One", json.dumps(sample)), {"One.Example.value | var value: Int"})

    def test_zip(self) -> None:
        with tempfile.TemporaryDirectory() as scratch:
            directory = Path(scratch)
            path = directory / "first.zip"
            release.write_archive(path, [Path("LICENSE")])
            with ZipFile(path) as archive:
                self.assertEqual(archive.namelist(), ["workshop-sdk/LICENSE"])
                self.assertEqual(archive.read("workshop-sdk/LICENSE"), Path("LICENSE").read_bytes())
            other = directory / "second.zip"
            release.write_archive(other, [Path("LICENSE")])
            self.assertEqual(other.read_bytes(), path.read_bytes())
            with self.assertRaises(ValueError):
                release.write_archive(other, [Path("../LICENSE")])

    def test_readable_conformances(self) -> None:
        self.assertEqual(release.readable({"UIBase | s:6UIBase9ListEntryV conformsTo s:s12IdentifiableP"}),
                         {"UIBase | UIBase.ListEntry conformsTo Swift.Identifiable"})
