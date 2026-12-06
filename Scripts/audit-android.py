"""Reconcile the pinned ZIP, extracted files, and provenance tables."""

import argparse
import csv
import hashlib
import re
import subprocess
from collections import Counter, defaultdict
from io import BytesIO
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_ARCHIVES = {
    "b5d74f45fdb82472d6e29cc777dcbbc33bae90a3a652bab000609d87c33d10c6",
    "4afab664e1484e7047123f4e01a071522a2f755c6b2c24d3be7d65310a67df9e",
}
ANDROID = "app/src/main/kotlin/com/mochyy/mochymusic/"
ROUTER = ANDROID + "ui/screens/NavigationBuilder.kt"
INVENTORY = ROOT / "SOURCE_INVENTORY.tsv"
CHECKLIST = ROOT / "PARITY_CHECKLIST.tsv"
CHECKLIST_FIELDS = [
    "ID", "Behavior", "Android path", "Android symbol", "Variant or setting",
    "Steps", "Expected result", "iOS path", "Test evidence", "Status", "Open work",
]
INVENTORY_FIELDS = [
    "Android path", "SHA-256", "Bytes", "Variant or project", "Contribution",
    "Disposition", "iOS path", "Checklist IDs", "Notes",
]
STATUSES = {"Pending", "Implemented", "Verified", "Blocked", "Approved Exception"}
ANDROID_ATTR = "{http://schemas.android.com/apk/res/android}"
MANIFEST_TOOLS = "{http://schemas.android.com/tools}"
DECLARATION = re.compile(
    r"^\s*(?:(?:private|internal|public|override|suspend|data|enum|abstract|sealed|open|inline)\s+)*"
    r"(?:fun|class|object|interface|typealias)\s+([A-Za-z0-9_]+)", re.M,
)


def read_table(path):
    with path.open(newline="", encoding="utf-8") as file:
        return list(csv.DictReader(file, delimiter="\t"))


def write_table(path, fields, rows):
    with path.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=fields, delimiter="\t", lineterminator="\n", quoting=csv.QUOTE_ALL)
        writer.writeheader()
        writer.writerows(rows)


def source_files(archive):
    assert digest(archive.read_bytes()) in EXPECTED_ARCHIVES, "Wrong snapshot SHA-256"
    result = {}
    roots = set()
    with ZipFile(archive) as source:
        for entry in source.infolist():
            if entry.is_dir():
                continue
            parent, separator, path = entry.filename.partition("/")
            assert separator and path and ".." not in PurePosixPath(path).parts, entry.filename
            assert path not in result, path
            roots.add(parent)
            result[path] = source.read(entry)
    assert len(roots) == 1
    assert len(result) == len({path.casefold() for path in result}), "Windows path collision"
    return result


def digest(contents):
    return hashlib.sha256(contents).hexdigest()


def variant(path):
    parts = path.split("/")
    if parts[0] == "app" and parts[1:2] == ["src"]:
        return parts[2]
    if parts[0] in {"providers", "modules"}:
        return ":".join(parts[:2])
    return "project"


def trace_id(prefix, value):
    return prefix + "-" + digest(value.encode())[:12]


def routes(data):
    text = data[ROUTER].decode()
    for match in re.finditer(r"^\s*composable\s*\(\s*(?:route\s*=\s*)?(\"[^\"]+\"|[\w.]+)", text, re.M):
        route = match.group(1).strip('"')
        yield {
            "ID": trace_id("ROUTE", route),
            "Behavior": "Open navigation destination " + route,
            "Android path": ROUTER,
            "Android symbol": route,
            "Variant or setting": "main",
            "Steps": f"Navigate to {route} from the Android navigation graph. Resolve any route arguments in the source.",
            "Expected result": "Destination registered for this route is reachable under its runtime gate.",
            "iOS path": "",
            "Test evidence": "",
            "Status": "Pending",
            "Open work": "Menu entry, prerequisites, alternate states and paired execution are still being traced.",
        }


def manifest_entries(data):
    kinds = {"activity", "activity-alias", "receiver", "service", "provider"}
    for path, contents in sorted(data.items()):
        if not path.startswith("app/src/") or not path.endswith("/AndroidManifest.xml"):
            continue
        root = ElementTree.fromstring(contents)
        for component in root.findall("./application/*"):
            if component.tag not in kinds:
                continue
            name = component.get(ANDROID_ATTR + "name")
            if not name:
                continue
            actions = [action.get(ANDROID_ATTR + "name", "") for action in component.findall(".//action")]
            categories = [category.get(ANDROID_ATTR + "name", "") for category in component.findall(".//category")]
            intent_data = []
            for item in component.findall(".//data"):
                intent_data.extend(key.removeprefix(ANDROID_ATTR) + "=" + value for key, value in item.attrib.items())
            flags = [
                key + "=" + component.get(ANDROID_ATTR + key)
                for key in ("enabled", "exported", "permission", "authorities", "targetActivity")
                if component.get(ANDROID_ATTR + key)
            ]
            operation = component.get(MANIFEST_TOOLS + "node")
            if operation:
                flags.append("tools:node=" + operation)
            identifiers = [*actions, *categories, *intent_data]
            intent = ", ".join(identifiers) if identifiers else "direct caller"
            description = ", ".join(flags) if flags else "manifest defaults"
            yield {
                "ID": trace_id("ENTRY", path + ":" + name),
                "Behavior": f"{component.tag} entry point {name}",
                "Android path": path,
                "Android symbol": name,
                "Variant or setting": variant(path) + "; " + description,
                "Steps": f"Inspect this component in the merged manifest. Resolve the call or trigger for {intent}.",
                "Expected result": f"Android applies the source declaration for {name} under {description}.",
                "iOS path": "",
                "Test evidence": "",
                "Status": "Pending",
                "Open work": "Identify and exercise the actual UI or system path, including conditional and disabled states.",
            }


def describe(path, contents):
    suffix = PurePosixPath(path).suffix.lower()
    if path.endswith("AndroidManifest.xml"):
        return "Application manifest and Android component declarations"
    if suffix in {".kt", ".java", ".c", ".cpp", ".h", ".cc", ".hpp", ".js", ".aidl", ".rs"}:
        names = DECLARATION.findall(contents.decode("utf-8", errors="replace"))[:5]
        return "Implementation " + (", ".join(names) or PurePosixPath(path).stem)
    if "/res/" in path:
        return "Android resource " + path.split("/res/", 1)[1]
    if "/assets/" in path:
        return "Runtime asset " + path.split("/assets/", 1)[1]
    if suffix in {".kts", ".toml", ".pro", ".properties", ".yml", ".yaml"} or path.endswith("CMakeLists.txt"):
        return "Build or project configuration " + PurePosixPath(path).name
    return PurePosixPath(path).name


def runtime_file(path):
    parts = path.split("/")
    return (
        len(parts) > 4 and parts[:2] == ["app", "src"] and parts[2] in {"main", "gms", "foss", "fdroid"}
    ) or (parts[0] in {"modules", "providers"} and "/src/main/" in path)


def pending_traces(data, represented):
    extension = {".kt", ".java", ".c", ".cc", ".cpp", ".h", ".js", ".aidl"}
    for path, contents in sorted(data.items()):
        if path in represented or not runtime_file(path):
            continue
        if not (PurePosixPath(path).suffix in extension or path.endswith("AndroidManifest.xml")):
            continue
        yield {
            "ID": trace_id("TRACE", path),
            "Behavior": "Resolve behavior of " + describe(path, contents),
            "Android path": path,
            "Android symbol": ", ".join(DECLARATION.findall(contents.decode("utf-8", errors="replace"))[:5]),
            "Variant or setting": variant(path),
            "Steps": "Open the recorded source and trace declarations to runtime callers.",
            "Expected result": "Discover and record independently testable behaviors, prerequisites, and fallbacks.",
            "iOS path": "",
            "Test evidence": "",
            "Status": "Pending",
            "Open work": "Source discovery lead. Does not establish runtime parity.",
        }


def read_build_surface(data):
    config = data["app/build.gradle.kts"].decode()
    projects = re.findall(r'^include\("([^"]+)"\)', data["settings.gradle.kts"].decode(), re.M)
    for project in projects:
        build = project.strip(":").replace(":", "/") + "/build.gradle.kts"
        assert build in data, build
        text = data[build].decode()
        assert text.strip(), build
    for source_set in ("main", "gms", "foss", "fdroid", "debug", "test", "androidTest"):
        prefix = f"app/src/{source_set}/"
        files = [path for path in data if path.startswith(prefix)]
        manifest = prefix + "AndroidManifest.xml"
        if manifest in data:
            ElementTree.fromstring(data[manifest])
        print(f"{source_set}: {len(files)} files ({'manifest parsed' if manifest in data else 'no manifest overlay'})")
    version_name = re.search(r'versionName\s*=\s*"([^"]+)"', config).group(1)
    version_code = re.search(r"versionCode\s*=\s*(\d+)", config).group(1)
    print(f"{len(projects)} Gradle projects; app version {version_name} ({version_code})")


def ios_blobs():
    paths = sorted(file.relative_to(ROOT).as_posix()
                   for file in (ROOT / "Mochy").rglob("*") if file.is_file())
    paths.append("LICENSE")
    if not (ROOT / ".git").exists():
        for path in paths:
            yield path, (ROOT / path).read_bytes()
        return
    # Use index bytes so Windows checkout line endings do not change reuse evidence.
    batch = subprocess.run(
        ["git", "-C", str(ROOT), "cat-file", "--batch"],
        input="".join(f":{path}\n" for path in paths).encode("utf-8"),
        stdout=subprocess.PIPE, check=True,
    )
    canonical = BytesIO(batch.stdout)
    for path in paths:
        header = canonical.readline()
        if header.endswith(b" missing\n"):
            yield path, (ROOT / path).read_bytes()
        else:
            _, kind, size = header.split()
            assert kind == b"blob", (path, header)
            yield path, canonical.read(int(size))
            assert canonical.read(1) == b"\n", path


def build_tables(data, update):
    checklist = read_table(CHECKLIST)
    ids = {row["ID"] for row in checklist}
    assert len(ids) == len(checklist), "Duplicate checklist ID"
    for row in checklist:
        assert row["Status"] in STATUSES, row
        assert row["Android path"] in data, row
        for target in row["iOS path"].split("; "):
            assert not target or (ROOT / target).is_file(), (row["ID"], target)
        if row["Status"] in {"Verified", "Approved Exception"}:
            assert row["Test evidence"], row
    represented = {row["Android path"] for row in checklist}
    represented.update({ROUTER})
    registered = {row["ID"]: row for row in [*routes(data), *manifest_entries(data)]}
    leads = {row["ID"]: row for row in pending_traces(data, represented)}
    if update:
        checklist.extend(row for key, row in registered.items() if key not in ids)
        checklist.extend(leads.values())
        write_table(CHECKLIST, CHECKLIST_FIELDS, checklist)
    else:
        assert set(registered) <= ids, "New navigation or manifest entries require checklist rows"
        assert not leads, "Unmapped behavior sources require checklist rows"

    mappings = defaultdict(list)
    for row in checklist:
        mappings[row["Android path"]].append(row)
    existing = {row["Android path"]: row for row in read_table(INVENTORY)} if INVENTORY.exists() else {}
    local_by_hash = defaultdict(list)
    for path, contents in ios_blobs():
        local_by_hash[digest(contents)].append(path)

    inventory = []
    for path, contents in sorted(data.items()):
        signature = digest(contents)
        cases = mappings[path]
        touched = sorted({entry for row in cases for entry in row["iOS path"].split("; ") if entry})
        disposition, notes = "tooling/test/reference", ""
        if runtime_file(path):
            disposition = "blocked"
            notes = "iOS mapping still open."
        if touched:
            disposition = "mapped to an iOS equivalent"
            notes = "Mapping applies to the linked behaviors. See the checklist for remaining states."
        if signature in local_by_hash:
            touched = sorted(local_by_hash[signature])
            disposition = "reused"
            notes = "Exact file bytes reused."
        old = existing.get(path)
        if old and old["Disposition"] == "ported":
            disposition, notes = old["Disposition"], old["Notes"]
            touched = old["iOS path"].split("; ")
        inventory.append({
            "Android path": path,
            "SHA-256": signature,
            "Bytes": str(len(contents)),
            "Variant or project": variant(path),
            "Contribution": describe(path, contents),
            "Disposition": disposition,
            "iOS path": "; ".join(touched),
            "Checklist IDs": "; ".join(item["ID"] for item in cases),
            "Notes": notes,
        })
    if update:
        write_table(INVENTORY, INVENTORY_FIELDS, inventory)
    else:
        stored = read_table(INVENTORY)
        if stored != inventory:
            previous = {row["Android path"]: row for row in stored}
            differences = [row["Android path"] for row in inventory if row != previous.get(row["Android path"])]
            assert False, f"Inventory drift. Changed source rows: {differences[:12]}. Run --update."
    print(f"{len(inventory)} archive files, {len(checklist)} checklist rows")
    print("Inventory:", dict(Counter(row["Disposition"] for row in inventory)))
    print("Checklist:", dict(Counter(row["Status"] for row in checklist)))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("extracted", type=Path)
    parser.add_argument("--update", action="store_true")
    args = parser.parse_args()
    data = source_files(args.archive)
    actual = {file.relative_to(args.extracted).as_posix(): file for file in args.extracted.rglob("*") if file.is_file()}
    missing = set(data) - set(actual)
    extra = set(actual) - set(data)
    changed = {path for path in set(data) & set(actual) if digest(data[path]) != digest(actual[path].read_bytes())}
    assert not (missing or extra or changed), (sorted(missing), sorted(extra), sorted(changed))
    print(f"ZIP matches extracted tree. {len(data)} paths checked by SHA-256.")
    read_build_surface(data)
    build_tables(data, args.update)


if __name__ == "__main__":
    main()
