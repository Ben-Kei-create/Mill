"""Check the deliberately single-line Localizable.strings resource format."""
from pathlib import Path
from collections import Counter
import re

root = Path(__file__).resolve().parents[1] / "Mill"
row = re.compile(r'^"((?:\\.|[^"])*)"\s*=\s*"((?:\\.|[^"])*)";\s*$')
specifier = re.compile(r'%(?:\d+\$)?(?:lld|ld|d|@|f|%)')

def load(language):
    result = {}
    for n, line in enumerate((root / f"{language}.lproj" / "Localizable.strings").read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("//"):
            continue
        match = row.fullmatch(line.strip())
        if not match:
            raise ValueError(f"{language}:{n} unsupported resource row")
        key, value = match.groups()
        if key in result:
            raise ValueError(f"{language}:{n} duplicate key {key}")
        if Counter(specifier.findall(key)) != Counter(specifier.findall(value)):
            raise ValueError(f"{language}:{n} format arguments differ for {key}")
        result[key] = value
    return result

ja, en = load("ja"), load("en")
if ja.keys() != en.keys():
    raise ValueError(f"Missing JA: {sorted(en.keys()-ja.keys())}; missing EN: {sorted(ja.keys()-en.keys())}")
print(f"{len(ja)} Japanese and English localization keys match with compatible format arguments")
