# Removes texts the code no longer uses: stale entries in the string catalogs, and their lines in keys.txt and in
# every language file. New texts get the next free numbers in keys.txt.
# Usage: python3 -I tools/translations/prune.py
import glob, json, os

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
catalogs = [os.path.join(root, p) for p in
            ["Ospa/Localizable.xcstrings", "OspaKit/Sources/OspaKit/Localizable.xcstrings", "Ospa/InfoPlist.xcstrings"]]
stale = set()
for path in catalogs:
    catalog = json.load(open(path, encoding="utf-8"))
    for key in [k for k, v in catalog["strings"].items() if v.get("extractionState") == "stale"]:
        del catalog["strings"][key]
        stale.add(key)
    with open(path, "w", encoding="utf-8") as file:
        json.dump(catalog, file, ensure_ascii=False, indent=2, separators=(",", " : "))
        file.write("\n")

numbers = set()
lines = open(os.path.join(here, "keys.txt"), encoding="utf-8").read().splitlines()
kept = []
for line in lines:
    number, key = line.split("|", 1)
    if key in stale:
        numbers.add(number)
    else:
        kept.append(line)
open(os.path.join(here, "keys.txt"), "w", encoding="utf-8").write("\n".join(kept) + "\n")
for path in glob.glob(os.path.join(here, "*.txt")):
    if path.endswith("keys.txt"):
        continue
    rows = open(path, encoding="utf-8").read().splitlines()
    rows = [row for row in rows if row.split("|", 1)[0] not in numbers]
    open(path, "w", encoding="utf-8").write("\n".join(rows) + "\n")
print("removed", sorted(stale))
