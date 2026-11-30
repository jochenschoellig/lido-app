# Writes the translations in tools/translations/<language>.txt into the string catalogs.
# keys.txt numbers the German source texts; a language file has one line "<number>|<text>" per text.
# Plurals: "<number>|@one=<text>@few=<text>@many=<text>@other=<text>" (the categories the language uses).
# Usage: python3 -I tools/translations/apply.py <language> [<language> …]
import json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
catalogs = {
    "app": os.path.join(root, "Ospa/Localizable.xcstrings"),
    "kit": os.path.join(root, "OspaKit/Sources/OspaKit/Localizable.xcstrings"),
    "plist": os.path.join(root, "Ospa/InfoPlist.xcstrings"),
}
loaded = {name: json.load(open(path)) for name, path in catalogs.items()}

keys = {}
for line in open(os.path.join(here, "keys.txt"), encoding="utf-8"):
    number, key = line.rstrip("\n").split("|", 1)
    keys[int(number)] = key.split("=", 1)[0] if key.startswith("NSLocalNetworkUsageDescription=") else key

def specifiers(text):
    return sorted(re.findall(r"%(?:lld|@|%)", text))

def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}

for language in sys.argv[1:]:
    seen = set()
    for line in open(os.path.join(here, f"{language}.txt"), encoding="utf-8"):
        line = line.rstrip("\n")
        if not line.strip():
            continue
        number, text = line.split("|", 1)
        number = int(number)
        key = keys[number]
        seen.add(number)
        if text.startswith("@"):
            forms = dict(part.split("=", 1) for part in text[1:].split("@"))
            for form in forms.values():
                assert specifiers(form) == specifiers(key), (language, number, form)
            localization = {"variations": {"plural": {name: unit(form) for name, form in forms.items()}}}
        else:
            if key != "NSLocalNetworkUsageDescription":
                assert specifiers(text) == specifiers(key), (language, number, text)
            localization = unit(text)
        found = False
        for catalog in loaded.values():
            entry = catalog["strings"].get(key)
            if entry is not None:
                entry.setdefault("localizations", {})[language] = localization
                found = True
        assert found, (language, number, key)
    missing = sorted(set(keys) - seen)
    assert not missing, (language, "missing", missing)

for name, path in catalogs.items():
    with open(path, "w", encoding="utf-8") as file:
        json.dump(loaded[name], file, ensure_ascii=False, indent=2, separators=(",", " : "))
        file.write("\n")
print("ok", " ".join(sys.argv[1:]))
