"""Check a new stable version and optionally update the SwiftPM binary target."""

import argparse
import re
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("version")
parser.add_argument("--checksum")
args = parser.parse_args()

if not re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", args.version):
    parser.error("Use MAJOR.MINOR.PATCH without a v prefix.")

manifest = Path("Package.swift")
text = manifest.read_text()
pattern = (
    r'url: "https://github\.com/Darktt/SwiftRime/releases/download/'
    r'(?P<version>[0-9]+\.[0-9]+\.[0-9]+)/CRime\.xcframework\.zip",\s*'
    r'checksum: "(?P<checksum>[0-9a-f]{64})"'
)
matches = list(re.finditer(pattern, text))
if len(matches) != 1:
    parser.error("Expected exactly one SwiftRime binary URL and checksum.")
target = matches[0]


def components(version):
    return tuple(map(int, version.split(".")))


if components(args.version) <= components(target["version"]):
    parser.error(f"Version must be newer than {target['version']}.")
if args.checksum is not None:
    if not re.fullmatch(r"[0-9a-f]{64}", args.checksum):
        parser.error("Expected a SHA-256 checksum.")
    # Replace from the end so the original match offsets stay valid.
    for field in ("checksum", "version"):
        start, end = target.span(field)
        text = text[:start] + getattr(args, field) + text[end:]
    manifest.write_text(text)
