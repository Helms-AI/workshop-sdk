"""Count all production files from the linked Swift test runner using LLVM coverage."""
from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass, asdict
from fractions import Fraction
from pathlib import Path

POLICY = Path(".coverage-thresholds.json")
METRICS = ("lines", "statements", "functions", "branches")

@dataclass
class Count:
    covered: int = 0
    total: int = 0

    @property
    def ratio(self) -> Fraction | None:
        return Fraction(self.covered, self.total) if self.total else None

    def add(self, hit: bool) -> None:
        self.covered += int(hit)
        self.total += 1

def target(previous: Fraction, total: int) -> Fraction:
    config = json.loads(POLICY.read_text())
    ceiling = Fraction(config["ceilingPercent"], 100)
    lift = min(Fraction(config["stepBasisPoints"], 10000), Fraction(config["stepUnits"], total))
    return max(previous, min(ceiling, previous + lift))

def changed(diff: str) -> dict[str, set[int]]:
    result: dict[str, set[int]] = {}
    name = ""
    for line in diff.splitlines():
        if line.startswith("+++ b/"):
            name = line[6:]
        match = re.match(r"^@@ -[0-9,]+ \+(\d+)(?:,(\d+))? @@", line)
        if match and name:
            first = int(match[1])
            result.setdefault(name, set()).update(range(first, first + int(match[2] or 1)))
    return result

def uninstrumented(source: str) -> Count:
    return Count(0, len(source.splitlines()))

def counts(report: Path, delta: dict[str, set[int]]) -> tuple[dict[str, Count], dict[str, Count]]:
    measured = {key: Count() for key in METRICS}
    modified = {key: Count() for key in METRICS}
    root = Path.cwd()
    sources = {str(p) for p in Path("packages").glob("*/Sources/**/*.swift")}
    visited: set[str] = set()
    for group in json.loads(report.read_text())["data"]:
        for file in group["files"]:
            name = str(Path(file["filename"]).relative_to(root))
            if name not in sources:
                continue
            visited.add(name)
            for key in METRICS:
                summary = file["summary"].get(key)
                if summary:
                    measured[key].covered += summary["covered"]
                    measured[key].total += summary["count"]
            lines = delta.get(name, set())
            if not lines:
                continue
            # LLVM segments extend up to the next segment. Ignore gaps and closing delimiters.
            hits: dict[int, bool] = {}
            segments = file["segments"]
            for segment, end in zip(segments, segments[1:]):
                start, _, executions, has_count, _, gap = segment[:6]
                if not has_count or gap:
                    continue
                for line in range(start, end[0] + int(end[1] > 1)):
                    if line in lines:
                        hits[line] = hits.get(line, False) or executions > 0
            for covered in hits.values():
                modified["lines"].add(covered)
        for fn in group["functions"]:
            if not fn["filenames"]:
                continue
            name = str(Path(fn["filenames"][0]).relative_to(root))
            if name in sources and name in delta and any(
                start <= line <= end for start, _, end, *_ in fn["regions"] for line in delta[name]
            ):
                modified["functions"].add(fn["count"] > 0)
    for name in sorted(sources - visited):
        source = Path(name).read_text()
        absent = uninstrumented(source)
        print(f"{name}: no LLVM mapping, charging {absent.total} uncovered lines")
        measured["lines"].total += absent.total
        modified["lines"].total += len(delta.get(name, set()))
        if re.search(r"\b(?:func|init|subscript)\b", source):
            raise ValueError(f"missing function instrumentation: {name}")
    return measured, modified

def uncovered(report: Path) -> list[str]:
    """Name each production function that no test reached, so that a changed total can be traced."""
    hits: dict[tuple[str, int, int, int, int], bool] = {}
    for group in json.loads(report.read_text())["data"]:
        for fn in group["functions"]:
            if not fn["filenames"]:
                continue
            name = str(Path(fn["filenames"][0]).relative_to(Path.cwd()))
            if "/Sources/" in name:
                first, column, last, end = fn["regions"][0][:4]
                key = (name, first, column, last, end)
                hits[key] = hits.get(key, False) or fn["count"] > 0
    return [f"{name}:{first}-{last}" for (name, first, _, last, _), hit in sorted(hits.items()) if not hit]

def enforce_patch(metric: str, patch: Count) -> None:
    policy = json.loads(POLICY.read_text())
    if patch.ratio is not None and patch.ratio < Fraction(policy["diffPercent"], 100):
        raise ValueError(f"{metric}: insufficient diff coverage")

def enforce_baseline(metric: str, current: Count, previous: Fraction, production_changed: bool) -> None:
    expected = target(previous, current.total) if production_changed else previous
    if current.ratio is None or current.ratio < expected:
        raise ValueError(f"{metric}: below coverage baseline or required lift")

def gate(report: Path, diff: Path, destination: Path) -> None:
    delta = changed(diff.read_text())
    measured, modified = counts(report, delta)
    has_change = any("/Sources/" in path and path.endswith(".swift") for path in delta)
    if has_change and all(len(delta.get(str(p), set())) == len(p.read_text().splitlines())
                          for p in Path("packages").glob("*/Sources/**/*.swift")):
        modified = measured
    config = json.loads(POLICY.read_text())
    errors: list[str] = []
    baseline = config["baseline"]
    for key in METRICS:
        value = measured[key]
        ratio = value.ratio
        old = Count(**baseline[key]).ratio if baseline.get(key) else None
        if ratio is None:
            print(f"{key}: unavailable from Swift LLVM")
            if old is not None:
                errors.append(f"{key}: lost instrumentation")
            baseline[key] = None
            continue
        patch = modified[key]
        print(f"{key}: {value.covered}/{value.total}, diff {patch.covered}/{patch.total}, baseline {old}")
        try:
            enforce_patch(key, patch)
            if old is not None:
                enforce_baseline(key, value, old, has_change)
        except ValueError as error:
            errors.append(str(error))
        baseline[key] = asdict(value)
    if errors:
        print("Functions that no test reached:", *uncovered(report), sep="\n  ")
        raise ValueError("; ".join(errors))
    destination.write_text(json.dumps(config, indent=2) + "\n")

if __name__ == "__main__":
    gate(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]))
