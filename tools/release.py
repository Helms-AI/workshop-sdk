"""Generate the SwiftPM surface and portable, versioned preview inputs."""
from __future__ import annotations

import hashlib
import json
import re
import platform
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
import sys
import subprocess
from dataclasses import dataclass
from pathlib import Path

FORBIDDEN = re.compile(
    r'\b(?:URLSession|ProcessInfo|NSWorkspace|FileManager|UserDefaults|NSXPC\w*|'
    r'DistributedNotificationCenter|FileHandle|NSPasteboard|NSHomeDirectory|'
    r'NSDistributedNotificationCenter|NSAppleScript|NSMachPort|SecItem\w+|'
    r'Process|NSTask|NSFileManager|NSUbiquitousKeyValueStore|NSRunningApplication)\b(?=\s*[.({<])'
    r'|\b(?:import\s+(?:Network|Security)\b|(?:dlopen|posix_spawn|popen|getenv|socket|connect|execv)(?=\s*\(|$))'
    r'|(?:fileURLWithPath:|contentsOfFile:|contentsOf: *URL|\.unsafeFlags\(|#filePath|/Users/|/Volumes/)'
    r'|\.package\(path:\s*"\.\./\.\./'
)

def audit(path: Path, source: str) -> None:
    for number, line in enumerate(source.splitlines(), start=1):
        if line.strip().startswith("//"):
            continue
        # The offline command reads an explicit signing seed from stdin.
        # Its only filesystem adapter stages the caller's requested output.
        root = Path("packages/workshop-manifest")
        if path == root / "Sources/ManifestCLI/main.swift":
            if line.strip() == "try FileHandle.standardInput.read(upToCount: 33) ?? Data()":
                continue
            line = re.sub(r"FileHandle\.standard(?:Output|Error)\.write\(", "", line)
        elif path == root / "Sources/WorkshopManifest/ManifestCommand.swift":
            if line.strip() == "let manager = FileManager.default":
                continue
        elif path == root / "Tests/WorkshopManifestTests/CommandTests.swift":
            line = line.replace('ProcessInfo.processInfo.environment["TMPDIR"]', '')
            line = re.sub(r'FileManager\.default\.(?:createDirectory|removeItem|createSymbolicLink)\(at: (?:scratch|output)\b', '', line)
        match = FORBIDDEN.search(line)
        if match:
            raise ValueError(f"{path}:{number}: forbidden access {match[0]}")

@dataclass(frozen=True)
class Comparison:
    added: list[str]
    removed: list[str]

@dataclass(frozen=True)
class Module:
    name: str
    package: str
    dependencies: list[str]
    fixtures: bool = False
    executable: str | None = None
    cli: str | None = None

@dataclass(frozen=True)
class Release:
    version: str
    abiEpoch: int
    swift: str
    macOS: int
    modules: list[Module]
    # One dynamic library for a host and the plugins it loads, so both use the same copy of these modules.
    sharedModules: list[str]

    @property
    def archive(self) -> str:
        return f"workshop-sdk-{self.version}.zip"

    @staticmethod
    def read(path: Path = Path("release.json")) -> Release:
        data = json.loads(path.read_text())
        modules = [Module(**m) for m in data.pop("modules")]
        return Release(modules=modules, **data)

    def validate(self, toolchain: str) -> None:
        number = r"(?:0|[1-9][0-9]*)"
        if not re.fullmatch(rf"{number}\.{number}\.{number}", self.version) or self.abiEpoch < 1:
            raise ValueError("invalid release version or ABI epoch")
        match = re.search(r"Swift version (\d+)\.(\d+)", toolchain)
        if not match or match[1] != "6" or tuple(map(int, match.groups())) < tuple(map(int, self.swift.split("."))):
            raise ValueError(f"expected Swift {self.swift} or newer within Swift 6")
        ready: set[str] = set()
        for module in self.modules:
            if (not re.fullmatch("[A-Z][a-zA-Z0-9]+", module.name)
                    or not re.fullmatch("[a-z][a-z0-9-]+", module.package)
                    or module.name in ready or not ready.issuperset(module.dependencies)):
                raise ValueError(f"invalid or unordered dependency for {module.name}")
            if (module.executable is not None or module.cli is not None) and (
                not re.fullmatch("[a-z-]+", module.executable or "")
                or not re.fullmatch("[A-Za-z]+", module.cli or "")
            ):
                raise ValueError("invalid executable product")
            ready.add(module.name)
        shared = set(self.sharedModules)
        if (not shared or len(shared) != len(self.sharedModules) or not ready.issuperset(shared)
                or any(not shared.issuperset(m.dependencies) for m in self.modules if m.name in shared)):
            raise ValueError("the shared library needs known modules and everything they depend on")

    @staticmethod
    def check(files: dict[Path, str]) -> None:
        for path, body in files.items():
            if not path.is_file() or path.read_text() != body:
                raise ValueError(f"stale generated metadata in {path}")

    def compare(self, previous: str, current: str, review: str | None) -> Comparison:
        before, after = set(previous.splitlines()), set(current.splitlines())
        change = Comparison(sorted(after - before), sorted(before - after))
        if change.removed:
            key = hashlib.sha256((previous + "\0" + current).encode()).hexdigest()
            if not review or not re.fullmatch(rf"{self.version} {key} https://github.com/Helms-AI/workshop-sdk/pull/[1-9][0-9]*", review):
                raise ValueError(f"breaking change needs explicit review for {key}")
        return change

    def manifest(self) -> str:
        shared = json.dumps(self.sharedModules)
        products = [f'        .library(name: "WorkshopSDK", type: .dynamic, targets: {shared}),']
        targets: list[str] = []
        for module in self.modules:
            name = module.name
            prefix = f"packages/{module.package}"
            products.append(f'        .library(name: "{name}", targets: ["{name}"]),')
            targets.append(f'        .target(name: "{name}", dependencies: {json.dumps(module.dependencies)}, path: "{prefix}/Sources/{name}"),')
            deps = json.dumps([name] + module.dependencies)
            resources = ', resources: [.copy("Fixtures")]' if module.fixtures else ""
            targets.append(f'        .testTarget(name: "{name}Tests", dependencies: {deps}, path: "{prefix}/Tests/{name}Tests"{resources}),')
            if module.executable and module.cli:
                products.append(f'        .executable(name: "{module.executable}", targets: ["{module.cli}"]),')
                targets.append(f'        .executableTarget(name: "{module.cli}", dependencies: ["{name}"], path: "{prefix}/Sources/{module.cli}"),')
        return "\n".join([
            f"// swift-tools-version: {self.swift}",
            "// Generated from release.json by tools/release.py.",
            "import PackageDescription", "",
            'let package = Package(', '    name: "WorkshopSDK",',
            f'    platforms: [.macOS(.v{self.macOS})],',
            "    products: [", *products, "    ],", "    targets: [", *targets, "    ],",
            "    swiftLanguageModes: [.v6]", ")", ""
        ])

    def generate(self, digest: str) -> dict[Path, str]:
        stamp = f"""// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {{
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {{
        WorkshopPluginBuildStamp(
            sdkVersion: "{self.version}",
            sdkAbiEpoch: {self.abiEpoch},
            sdkInterfaceSHA256: "{digest}"
        )
    }}()
}}
"""
        readme = Path("README.md")
        install, count = re.subn(
            r'(?<=workshop-sdk\.git", exact: ")[^"]+', self.version, readme.read_text())
        if count != 1:
            raise ValueError("expected one SDK installation example")
        return {
            readme: install,
            Path("Package.swift"): self.manifest(),
            Path("packages/workshop-contracts/Sources/WorkshopContracts/WorkshopSDKRelease.swift"): stamp,
            Path("preview.json"): json.dumps({
                "version": self.version, "abiEpoch": self.abiEpoch, "interfaceDigest": digest,
                "swift": self.swift, "macOS": self.macOS, "archive": self.archive,
                "package": "workshop-sdk", "products": [m.name for m in self.modules]
            }, indent=2) + "\n"
        }

def surface(name: str, graph: str) -> set[str]:
    result: set[str] = set()
    data = json.loads(graph)
    for symbol in data["symbols"]:
        path = ".".join(symbol["pathComponents"])
        declaration = "".join(f["spelling"] for f in symbol["declarationFragments"])
        result.add(f"{name}.{path} | {declaration}")
    for edge in data.get("relationships", []):
        if edge["kind"] in ("conformsTo", "inheritsFrom", "requirementOf"):
            result.add(f'{name} | {edge["source"]} {edge["kind"]} {edge["target"]}')
    return result

def readable(lines: set[str]) -> set[str]:
    edges = {line for line in lines if re.match(r"^\w+ \| s:", line)}
    if not edges:
        return lines
    source = "\n".join(line.replace(" s:", " $s") for line in sorted(edges)) + "\n"
    decoded = subprocess.check_output(["xcrun", "swift-demangle", "-compact"], input=source, text=True)
    return (lines - edges) | set(decoded.splitlines())

def snapshot(definition: Release) -> str:
    """Extract the same public Swift declarations used by DocC, without paths or comments."""
    build = Path(subprocess.check_output(
        ["swift", "build", "--disable-sandbox", "--build-system", "native", "--show-bin-path"], text=True).strip())
    modules = build / "Modules" if (build / "Modules").is_dir() else build
    target = f"{platform.machine()}-apple-macosx{definition.macOS}.0"
    sdk = subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip()
    lines: set[str] = set()
    for module in definition.modules:
        with tempfile.TemporaryDirectory() as folder:
            subprocess.run([
                "xcrun", "swift-symbolgraph-extract", "-module-name", module.name,
                "-target", target, "-I", str(modules), "-sdk", sdk, "-output-dir", folder,
                "-minimum-access-level", "public", "-skip-synthesized-members",
            ], check=True)
            files = list(Path(folder).glob("*.symbols.json"))
            if not files:
                raise ValueError(f"missing symbol graph for {module.name}")
            for path in files:
                lines.update(surface(module.name, path.read_text()))
    return "".join(line + "\n" for line in sorted(readable(lines)))

def write_archive(destination: Path, paths: list[Path]) -> None:
    with ZipFile(destination, "w") as bundle:
        for source in sorted(paths):
            if (source.is_absolute() or ".." in source.parts or source.is_symlink()
                    or source.resolve() != Path.cwd() / source):
                raise ValueError(f"unsafe archive entry {source}")
            info = ZipInfo(f"workshop-sdk/{source.as_posix()}")
            info.external_attr = (0o100755 if source.suffix == ".sh" else 0o100644) << 16
            bundle.writestr(info, source.read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=9)

def distribution(definition: Release) -> None:
    previous = Path("../previous-api.txt")
    approval = Path("BREAKING-REVIEW")
    api = Path("API.txt").read_text()
    changes = definition.compare(previous.read_text() if previous.is_file() else "", api,
                                 approval.read_text().strip() if approval.is_file() else None)
    report = {
        "version": definition.version,
        "baseline": hashlib.sha256(previous.read_bytes()).hexdigest() if previous.is_file() else None,
        "interfaceDigest": hashlib.sha256(api.encode()).hexdigest(),
        "added": len(changes.added), "removed": changes.removed,
        "review": approval.read_text().strip() if approval.is_file() else None
    }
    folder = Path("dist")
    folder.mkdir(exist_ok=True)
    paths = [Path(p) for p in ("LICENSE","Package.swift","release.json","README.md","API.txt","preview.json",
                               ".coverage-thresholds.json","pyrightconfig.json")]
    for tree in ("packages","Schemas","Examples","Fixtures","Documentation","tools","tests"):
        paths.extend(p for p in Path(tree).rglob("*") if p.is_file()
                     and not any(part.startswith(".") or part == "__pycache__" for part in p.parts)
                     and p.suffix in (".json", ".swift", ".md", ".py", ".sh", ".sb"))
    write_archive(folder / definition.archive, paths)
    for asset in ("preview.json", "API.txt", "LICENSE", "release.json"):
        (folder / asset).write_bytes(Path(asset).read_bytes())
    (folder / "compatibility.json").write_text(json.dumps(report, indent=2) + "\n")
    (folder / "SHA256SUMS").write_text("".join(
        f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n"
        for p in sorted(folder.iterdir()) if p.is_file() and p.name != "SHA256SUMS"
    ))

def consumer(pin: str) -> str:
    if re.fullmatch("[a-f0-9]{40}", pin):
        strategy = "revision"
    elif re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", pin):
        strategy = "exact"
    else:
        raise ValueError("provide a full revision or an exact release")
    local = Path("Examples/Package.swift").read_text()
    spec = f'.package(url: "https://github.com/Helms-AI/workshop-sdk.git", {strategy}: "{pin}")'
    return local.replace('.package(name: sdk, path: "..")', spec)

def main(action: str) -> None:
    definition = Release.read()
    definition.validate(subprocess.check_output(["swift", "--version"], text=True))
    files = definition.generate(hashlib.sha256(Path("API.txt").read_bytes()).hexdigest())
    if action in ("snapshot", "verify-api"):
        api = snapshot(definition)
        if action == "verify-api":
            definition.check({Path("API.txt"): api})
            return
        Path("API.txt").write_text(api)
        files = definition.generate(hashlib.sha256(api.encode()).hexdigest())
    if action in ("generate", "snapshot"):
        for dest, body in files.items():
            dest.write_text(body)
    elif action in ("check", "package"):
        definition.check(files)
        for folder in ("packages", "Examples"):
            for path in Path(folder).rglob("*.swift"):
                if ".build" not in path.parts:
                    audit(path, path.read_text())
        if action == "package":
            distribution(definition)
    else:
        raise ValueError("expected check, generate, snapshot, verify-api or package")

if __name__ == "__main__":
    main(sys.argv[1])
