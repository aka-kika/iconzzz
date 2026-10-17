#!/usr/bin/env python3
"""Checks .icon documents (icon.json) against Icon Composer's community schema.

    ./script/check-icon-json.py <file.icon | icon.json> ...
    ./script/check-icon-json.py --library          # every document in ../icon-composer/

Run it after changing how iconzzz writes documents (IconComposerService). The
schema is empirical — Apple does not publish one — so a pass means "matches
what Icon Composer is known to write", and ictool rendering stays the final
word. Standard library only; the schema is vendored in script/vendor/.
"""
import json, pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent
schema = json.loads((HERE / "vendor" / "icon-schema.json").read_text())
defs = schema.get("$defs", {})
TYPES = {"object": dict, "array": list, "string": str, "boolean": bool, "null": type(None)}

def check(v, s, path, errs):
    # 2020-12: $ref and its sibling keywords BOTH apply (like allOf), not merged.
    if isinstance(s, dict) and "$ref" in s:
        check(v, defs[s["$ref"].split("/")[-1]], path, errs)
        rest = {k: val for k, val in s.items() if k != "$ref"}
        if rest:
            # siblings only add constraints; don't let them re-judge unknown keys
            rest.pop("additionalProperties", None)
            check(v, rest, path, errs)
        return
    if s is True or s == {}: return
    if s is False: errs.append(f"{path}: not allowed"); return
    t = s.get("type")
    if t:
        ts = t if isinstance(t, list) else [t]
        ok = any((tt == "number" and isinstance(v, (int, float)) and not isinstance(v, bool)) or
                 (tt == "integer" and isinstance(v, int) and not isinstance(v, bool)) or
                 (tt in TYPES and isinstance(v, TYPES[tt])) for tt in ts)
        if not ok: errs.append(f"{path}: expected {t}, got {type(v).__name__}"); return
    if "enum" in s and v not in s["enum"]: errs.append(f"{path}: {v!r} not in {s['enum']}")
    if "const" in s and v != s["const"]: errs.append(f"{path}: {v!r} != {s['const']!r}")
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        if "minimum" in s and v < s["minimum"]: errs.append(f"{path}: {v} < {s['minimum']}")
        if "maximum" in s and v > s["maximum"]: errs.append(f"{path}: {v} > {s['maximum']}")
    if isinstance(v, str) and "pattern" in s and not re.search(s["pattern"], v):
        errs.append(f"{path}: {v!r} does not match {s['pattern']}")
    if isinstance(v, dict):
        props = s.get("properties", {})
        for r in s.get("required", []):
            if r not in v: errs.append(f"{path}: missing required '{r}'")
        for k, val in v.items():
            if k in props: check(val, props[k], f"{path}.{k}", errs)
            elif s.get("additionalProperties") is False: errs.append(f"{path}: unknown key '{k}'")
            elif isinstance(s.get("additionalProperties"), dict): check(val, s["additionalProperties"], f"{path}.{k}", errs)
    if isinstance(v, list):
        if "minItems" in s and len(v) < s["minItems"]: errs.append(f"{path}: fewer than {s['minItems']} items")
        pre = s.get("prefixItems", [])
        for i, item in enumerate(v):
            if i < len(pre): check(item, pre[i], f"{path}[{i}]", errs)
            elif "items" in s: check(item, s["items"], f"{path}[{i}]", errs)
    for key in ("allOf",):
        for sub in s.get(key, []): check(v, sub, path, errs)
    for key in ("oneOf", "anyOf"):
        if key in s:
            results = []
            for sub in s[key]:
                e = []; check(v, sub, path, e); results.append(e)
            passing = sum(1 for e in results if not e)
            if passing == 0: errs.append(f"{path}: matches none of {key} ({min(results, key=len)[0] if results else ''})")
            elif key == "oneOf" and passing > 1: errs.append(f"{path}: matches {passing} of oneOf")


def documents(args):
    if args == ["--library"]:
        yield from sorted((HERE.parent.parent / "icon-composer").glob("*.icon"))
        return
    yield from (pathlib.Path(a) for a in args)

failed = 0
for doc in documents(sys.argv[1:]):
    manifest = doc / "icon.json" if doc.suffix == ".icon" else doc
    errs = []
    data = json.loads(manifest.read_text())
    check(data, schema, "$", errs)
    # the schema cannot see the disk: every referenced asset must exist
    assets = manifest.parent / "Assets"
    for group in data.get("groups", []):
        for layer in group.get("layers", []):
            name = layer.get("image-name")
            if name and not (assets / name).exists():
                errs.append(f"$: layer '{layer.get('name')}' points at missing Assets/{name}")
    print(("ok      " if not errs else "INVALID ") + str(doc))
    for e in errs[:6]:
        print("        " + e)
    failed += bool(errs)
sys.exit(1 if failed else 0)
