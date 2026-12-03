"""Writes the App Store image specs for one language and all devices from tools/appstore/text/<lang>.json.

Usage: python3 -I tools/appstore/make_specs.py <lang> <output folder>
Writes <output folder>/{iphone,ipad,mac}-<lang>.json for tools/app_store_art.swift.

Text file: {"slides": {"<slide>": ["headline", "subline"], ...}, "cover_mac": "subline of 4-cover on the Mac",
            "features": [["title", "detail"], ... six]}
Headlines contain exactly one \\n (two lines everywhere). A \\n in a subline or a feature detail is the preferred
break on the iPhone; the iPad keeps it in sublines, the Mac (wide text column) and the iPad's feature rows drop it.
"""
import json
import pathlib
import sys

SLIDES = [  # name, layout, raw screenshot
    ("1-hero", "hero", "1-dashboard"),
    ("2-light", None, "2-light"),
    ("3-temperature", None, "3-temperature"),
    ("4-cover", None, "4-cover"),
    ("5-messages", None, "6-messages"),
    ("6-filter", None, "5-filter"),
    ("7-local", None, None),
]
SYMBOLS = ["house.fill", "person.crop.circle.badge.xmark", "lock.fill",
           "chevron.left.forwardslash.chevron.right", "macbook.and.iphone", "globe"]
DEVICES = {"iphone": (1320, 2868), "ipad": (2064, 2752), "mac": (2880, 1800)}

lang, out = sys.argv[1], pathlib.Path(sys.argv[2])
root = pathlib.Path(__file__).resolve().parent
text = json.loads((root / "text" / f"{lang}.json").read_text())
if len(text["features"]) != len(SYMBOLS):
    sys.exit(f"{lang}: needs {len(SYMBOLS)} features")
out.mkdir(parents=True, exist_ok=True)

for device, (width, height) in DEVICES.items():
    slides = []
    for name, layout, shot in SLIDES:
        headline, subline = text["slides"][name]
        if headline.count("\n") != 1:
            sys.exit(f"{lang} {name}: the headline needs exactly one line break")
        if device == "mac":
            subline = text.get("cover_mac", subline) if name == "4-cover" else subline
            subline = subline.replace("\n", " ")
        slide = {"name": name, "headline": headline, "subline": subline}
        if layout:
            slide["layout"] = layout
        if shot:
            slide["screenshot"] = f"build/appstore/raw/{device}-{lang}-{shot}.png"
        else:
            slide["features"] = [
                {"symbol": symbol, "title": title, "detail": detail if device == "iphone" else detail.replace("\n", " ")}
                for symbol, (title, detail) in zip(SYMBOLS, text["features"])
            ]
        slides.append(slide)
    spec = {"width": width, "height": height, "icon": "build/appstore/icon.png", "slides": slides}
    if device != "iphone":
        spec["device"] = device
    (out / f"{device}-{lang}.json").write_text(json.dumps(spec, ensure_ascii=False, indent=2) + "\n")
