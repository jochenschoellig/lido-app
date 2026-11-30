# Copies the texts the compiler found (String(localized:), Text("…"), …) from a build's .stringsdata files into a
# String Catalog: new keys are added, keys no longer in the code are marked stale. Xcode does this when building
# in the IDE, xcodebuild does not.
# Usage: python3 -I tools/sync_strings.py <objects dir with .stringsdata> <Localizable.xcstrings>
import json, os, sys

objects, catalog_path = sys.argv[1], sys.argv[2]
keys = {}
for root, _, files in os.walk(objects):
    for name in files:
        if not name.endswith(".stringsdata"):
            continue
        data = json.load(open(os.path.join(root, name)))
        for entry in data.get("tables", {}).get("Localizable", []):
            keys.setdefault(entry["key"], entry.get("comment", ""))

catalog = json.load(open(catalog_path))
strings = catalog.setdefault("strings", {})
added = 0
for key, comment in keys.items():
    entry = strings.setdefault(key, {})
    if not entry:
        added += 1
    entry.pop("extractionState", None)
    if comment:
        entry["comment"] = comment
stale = 0
for key, entry in strings.items():
    if key not in keys:
        entry["extractionState"] = "stale"
        stale += 1
catalog["strings"] = dict(sorted(strings.items(), key=lambda item: item[0].lower()))
with open(catalog_path, "w") as file:
    json.dump(catalog, file, ensure_ascii=False, indent=2, separators=(",", " : "))
    file.write("\n")
print(f"{len(keys)} keys, {added} new, {stale} stale")
