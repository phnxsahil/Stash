#!/usr/bin/env python3
"""Fail the build when the app draws an icon font the APK does not carry.

Flutter draws CupertinoIcons and Material Icons from font files bundled at build
time. A missing font does not break the build: every glyph silently renders as
an empty box on the phone. This check reads the Dart source for the icon
families it uses, then opens the built APK and confirms each family is inside
it. Run it after `flutter build apk`, before publishing.
"""
from __future__ import annotations

import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"

# Icon family -> the font family name Flutter records in FontManifest.json.
FAMILIES = {
    "CupertinoIcons": "CupertinoIcons",
    "Icons": "MaterialIcons",
}


def used_families() -> dict[str, list[str]]:
    used: dict[str, list[str]] = {}
    for path in sorted(LIB.rglob("*.dart")):
        text = path.read_text()
        for prefix in FAMILIES:
            hits = re.findall(rf"\b{prefix}\.([A-Za-z_][A-Za-z0-9_]*)", text)
            if hits:
                used.setdefault(prefix, [])
                used[prefix].append(f"{path.name}: {', '.join(sorted(set(hits)))}")
    return used


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("usage: check_apk_fonts.py path/to/app.apk", file=sys.stderr)
        return 2
    apk = pathlib.Path(argv[1])
    if not apk.exists():
        print(f"APK not found: {apk}", file=sys.stderr)
        return 1

    used = used_families()
    if not used:
        print("no icon fonts referenced in lib/, nothing to check")
        return 0

    with zipfile.ZipFile(apk) as bundle:
        names = bundle.namelist()
        try:
            manifest = bundle.read("assets/flutter_assets/FontManifest.json").decode()
        except KeyError:
            print("the APK has no FontManifest.json: no fonts were bundled", file=sys.stderr)
            return 1

    problems = []
    for prefix, where in used.items():
        family = FAMILIES[prefix]
        # A font from a dependency is registered under a namespaced family,
        # "packages/cupertino_icons/CupertinoIcons", so accept either form.
        families = re.findall(r'"family"\s*:\s*"([^"]+)"', manifest)
        in_manifest = any(f == family or f.endswith("/" + family) for f in families)
        if not in_manifest:
            problems.append(
                f"{prefix} is used in the app but the APK does not bundle the "
                f"{family} font (missing dependency in pubspec.yaml). Used at: "
                + "; ".join(where)
            )
            continue
        # The manifest entry is enough for Flutter, but prove the file is there.
        # A dependency's font lives under packages/<package>/assets/, so match
        # on the file name rather than on a fixed directory.
        wanted = family.split("Icons")[0].lower()
        font_file = next(
            (
                n
                for n in names
                if n.lower().endswith((".ttf", ".otf")) and wanted in n.lower()
            ),
            None,
        )
        if font_file is None:
            problems.append(
                f"{family} is in FontManifest.json but no {family} font file is in the APK"
            )

    if problems:
        for problem in problems:
            print("FONT CHECK FAILED: " + problem, file=sys.stderr)
        # Dump what the package actually contains, so the reason is in the log
        # instead of needing a second run to find out.
        print("--- FontManifest.json ---", file=sys.stderr)
        print(manifest, file=sys.stderr)
        print("--- font files in the APK ---", file=sys.stderr)
        for name in names:
            if name.lower().endswith((".ttf", ".otf")):
                print(name, file=sys.stderr)
        print("--- pubspec dependencies ---", file=sys.stderr)
        print((ROOT / "pubspec.yaml").read_text()[:800], file=sys.stderr)
        return 1

    print("font check passed: " + ", ".join(sorted(used)) + " bundled")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
