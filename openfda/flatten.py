#!/usr/bin/env python3
"""flatten.py <study> < openFDA JSON: one JSON row per value, for the small tobacco studies."""
import json, sys

def walk(value, path):
    if isinstance(value, dict):
        for k, v in value.items():
            yield from walk(v, f"{path}.{k}" if path else k)
    elif isinstance(value, list):
        for i, v in enumerate(value, 1):
            yield from walk(v, f"{path}[{i}]")
    elif value is not None:
        yield path, value if isinstance(value, str) else json.dumps(value)

for n, r in enumerate(json.load(sys.stdin)["results"], 1):
    for field, value in walk(r, ""):
        print(json.dumps({"study": sys.argv[1], "record": n, "field": field, "value": value}))
