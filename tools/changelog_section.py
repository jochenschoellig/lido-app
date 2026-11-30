# Prints the notes of one version from CHANGELOG.md, e.g. for a GitHub release or TestFlight.
# Usage: python3 -I tools/changelog_section.py 0.6.0      (or "Unreleased")
import os, re, sys

version = sys.argv[1]
path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "CHANGELOG.md")
text = open(path, encoding="utf-8").read()
match = re.search(r"^## \[" + re.escape(version) + r"\][^\n]*\n(.*?)(?=^## \[|^\[[^\]]+\]: )", text, re.S | re.M)
if not match:
    sys.exit(f"Version {version} not found in CHANGELOG.md")
print(match.group(1).strip())
