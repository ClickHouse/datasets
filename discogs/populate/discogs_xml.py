#!/usr/bin/env python3
"""Convert a Discogs monthly XML dump to JSONEachRow on stdout.

The dumps are one big XML document per entity - releases.xml is over 100 GB uncompressed - so this
streams: iterparse, take each finished element, clear it, never hold more than one. Nested lists come
out as arrays of tuples in the order ClickHouse's Tuple expects, which is why every extractor here
returns a fixed-length list rather than a dict.

  discogs_xml.py artists|labels|masters|releases [--tracks <file>] < dump.xml > out.jsonl

`--tracks` is only meaningful for releases: tracklists are an order of magnitude more rows than the
releases themselves, so they go to their own file and their own table rather than a nested column.
"""
import json, sys
import xml.etree.ElementTree as ET

ROOT = {"artists": "artist", "labels": "label", "masters": "master", "releases": "release"}


def text(el, path, default=""):
    f = el.find(path)
    return f.text if f is not None and f.text is not None else default


def texts(el, path):
    return [c.text for c in el.findall(path) if c.text]


def int_or_zero(s):
    try:
        return int(s)
    except (TypeError, ValueError):
        return 0


def named_refs(el, path):
    """<aliases><name id="123">Foo</name></aliases> -> [[123, "Foo"], ...]"""
    return [[int_or_zero(c.get("id")), c.text or ""] for c in el.findall(path)]


def credits(el, path):
    """An <artists> or <extraartists> block: id, name, anv (as-credited name), join phrase, role."""
    out = []
    for a in el.findall(path):
        out.append([int_or_zero(text(a, "id")), text(a, "name"), text(a, "anv"),
                    text(a, "join"), text(a, "role")])
    return out


def artist(el):
    return {
        "id": int_or_zero(text(el, "id")),
        "name": text(el, "name"),
        "realname": text(el, "realname"),
        "profile": text(el, "profile"),
        "data_quality": text(el, "data_quality"),
        "urls": texts(el, "urls/url"),
        "namevariations": texts(el, "namevariations/name"),
        "aliases": named_refs(el, "aliases/name"),
        "groups": named_refs(el, "groups/name"),
        "members": named_refs(el, "members/name"),
    }


def label(el):
    parent = el.find("parentLabel")
    return {
        "id": int_or_zero(text(el, "id")),
        "name": text(el, "name"),
        "contact_info": text(el, "contactinfo"),
        "profile": text(el, "profile"),
        "data_quality": text(el, "data_quality"),
        "urls": texts(el, "urls/url"),
        "parent_label_id": int_or_zero(parent.get("id")) if parent is not None else 0,
        "parent_label_name": (parent.text or "") if parent is not None else "",
        "sublabels": named_refs(el, "sublabels/label"),
    }


def master(el):
    return {
        "id": int_or_zero(el.get("id")),
        "main_release": int_or_zero(text(el, "main_release")),
        "title": text(el, "title"),
        "year": int_or_zero(text(el, "year")),
        "artists": credits(el, "artists/artist"),
        "genres": texts(el, "genres/genre"),
        "styles": texts(el, "styles/style"),
        "data_quality": text(el, "data_quality"),
        "videos": len(el.findall("videos/video")),
    }


def companies(el):
    """<company> carries its role in entity_type_name ("Recorded At", "Pressed By"), not in <role>."""
    return [[int_or_zero(text(c, "id")), text(c, "name"), text(c, "catno"), text(c, "entity_type_name")]
            for c in el.findall("companies/company")]


def formats(el):
    out = []
    for f in el.findall("formats/format"):
        out.append([f.get("name") or "", int_or_zero(f.get("qty")), f.get("text") or "",
                    texts(f, "descriptions/description")])
    return out


def release(el):
    m = el.find("master_id")
    return {
        "id": int_or_zero(el.get("id")),
        "status": el.get("status") or "",
        "title": text(el, "title"),
        "country": text(el, "country"),
        "released": text(el, "released"),
        "notes": text(el, "notes"),
        "data_quality": text(el, "data_quality"),
        "master_id": int_or_zero(m.text) if m is not None else 0,
        "is_main_release": (m is not None and m.get("is_main_release") == "true"),
        "artists": credits(el, "artists/artist"),
        "extraartists": credits(el, "extraartists/artist"),
        "labels": [[int_or_zero(l.get("id")), l.get("name") or "", l.get("catno") or ""]
                   for l in el.findall("labels/label")],
        "companies": companies(el),
        "formats": formats(el),
        "genres": texts(el, "genres/genre"),
        "styles": texts(el, "styles/style"),
        "identifiers": [[i.get("type") or "", i.get("value") or "", i.get("description") or ""]
                        for i in el.findall("identifiers/identifier")],
        "videos": len(el.findall("videos/video")),
        "track_count": len(el.findall("tracklist/track")),
    }


def seconds(duration):
    """'3:45' or '1:02:03' to seconds; 0 for the many tracks that carry no duration at all."""
    parts = duration.split(":")
    if not 2 <= len(parts) <= 3:
        return 0
    try:
        n = 0
        for p in parts:
            n = n * 60 + int(p)
        return n if 0 < n < 86400 else 0
    except ValueError:
        return 0


def tracks(el, release_id):
    for n, t in enumerate(el.findall("tracklist/track"), 1):
        d = text(t, "duration")
        yield {
            "release_id": release_id,
            "sequence": n,
            "position": text(t, "position"),
            "title": text(t, "title"),
            "duration": d,
            "duration_seconds": seconds(d),
            "artists": credits(t, "artists/artist"),
        }


EXTRACT = {"artists": artist, "labels": label, "masters": master, "releases": release}


def main():
    kind = sys.argv[1]
    track_file = None
    if "--tracks" in sys.argv:
        track_file = open(sys.argv[sys.argv.index("--tracks") + 1], "w", encoding="utf-8")
    tag, extract = ROOT[kind], EXTRACT[kind]

    out = sys.stdout
    n = 0
    # iterparse builds the tree as it goes, so clearing the element that was just handled is not
    # enough - the root keeps a reference to every one of them, and releases.xml would need 100 GB of
    # memory. Clearing the root after each element is what actually frees them.
    context = ET.iterparse(sys.stdin.buffer, events=("start", "end"))
    _, root = next(context)
    depth = 0
    for event, el in context:
        if event == "start":
            depth += 1
            continue
        depth -= 1
        # Only the root's own children. labels.xml nests <label> inside <sublabels>, and matching on
        # the tag alone turns every sublabel into an empty row.
        if depth != 0 or el.tag != tag:
            continue
        row = extract(el)
        out.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
        if track_file is not None:
            for t in tracks(el, row["id"]):
                track_file.write(json.dumps(t, ensure_ascii=False, separators=(",", ":")) + "\n")
        el.clear()
        root.clear()
        n += 1
        if n % 500000 == 0:
            print(f"{kind}: {n}", file=sys.stderr, flush=True)
    if track_file is not None:
        track_file.close()
    print(f"{kind}: {n} total", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
