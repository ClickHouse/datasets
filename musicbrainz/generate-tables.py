#!/usr/bin/env python3
"""Regenerate the ATTACH TABLE statements from MusicBrainz's own DDL.

MusicBrainz publishes its database as PostgreSQL COPY output: one headerless TSV per table, columns in
the order CreateTables.sql declares them. Transcribing 33 column lists by hand would be a slow way to
introduce a typo, so they are generated from that file and committed. Run this again after a schema
change upstream, and check the diff.

  musicbrainz/generate-tables.py [<path to CreateTables.sql>]
"""
import os, re, subprocess, sys, urllib.request

DDL_URL = "https://raw.githubusercontent.com/metabrainz/musicbrainz-server/master/admin/sql/CreateTables.sql"
HERE = os.path.dirname(os.path.abspath(__file__))

# table -> (ORDER BY, one line on what it is). The selection is the core entity graph - artist to
# credit to release to medium to track to recording - plus labels, areas, works and tags. MusicBrainz
# has 364 tables; the rest are edit history, moderation and search indexes.
TABLES = {
    "area":                             ("id", "a place: country, subdivision, city or district"),
    "area_type":                        ("id", "what kind of place an area is"),
    "artist":                           ("id", "a person, group, orchestra or character"),
    "artist_alias":                     ("id", "another name an artist is known by, including in other scripts"),
    "artist_credit":                    ("id", "a credit line as printed, which may name several artists"),
    "artist_credit_name":               ("artist_credit, position", "one artist's part of a credit line, with its join phrase"),
    "artist_type":                      ("id", "person, group, orchestra, choir, character or other"),
    "gender":                           ("id", "the gender recorded for a person"),
    "label":                            ("id", "a label, imprint, publisher or pressing plant"),
    "label_type":                       ("id", "what kind of label"),
    "language":                         ("id", "an ISO 639 language"),
    "medium":                           ("release, position", "one disc of a release"),
    "medium_format":                    ("id", "CD, vinyl, cassette, digital media and the rest"),
    "recording":                        ("id", "a distinct recorded performance, which many tracks may point at"),
    "release":                          ("id", "one issue of a release group: this pressing, in this country, with this barcode"),
    "release_country":                  ("release, country", "where and when a release was issued"),
    "release_group":                    ("id", "the album itself, above its individual pressings"),
    "release_group_primary_type":       ("id", "album, single, EP, broadcast or other"),
    "release_group_secondary_type":     ("id", "compilation, soundtrack, live, remix and so on"),
    "release_group_secondary_type_join": ("release_group, secondary_type", "a release group's secondary types"),
    "release_label":                    ("release, id", "the label and catalogue number a release was issued under"),
    "release_packaging":                ("id", "jewel case, digipak, cardboard sleeve and the rest"),
    "release_status":                   ("id", "official, promotion, bootleg or pseudo-release"),
    "release_unknown_country":          ("release", "a release whose issue date is known but whose country is not"),
    "script":                           ("id", "an ISO 15924 writing system"),
    "tag":                              ("id", "a free-text tag and how often it has been used"),
    "artist_tag":                       ("artist, tag", "a tag applied to an artist, with its vote count"),
    "label_tag":                        ("label, tag", "a tag applied to a label"),
    "recording_tag":                    ("recording, tag", "a tag applied to a recording"),
    "release_group_tag":                ("release_group, tag", "a tag applied to a release group"),
    "track":                            ("medium, position", "one track on one medium, pointing at a recording"),
    "work":                            ("id", "the composition, as distinct from any recording of it"),
    "work_type":                        ("id", "song, symphony, opera, sonata and the rest"),
    # Relationships. Everything in MusicBrainz is connected through one generic model: an l_<a>_<b>
    # row joins two entities, and the `link` it points at says what the relationship is and when it
    # held. These three pairs are the ones worth having - a recording of a work, a person in a band,
    # and an artist behind an album.
    "link":                             ("id", "one relationship: its type, and the dates it held"),
    "link_type":                        ("id", "what a relationship means, in both directions"),
    "l_recording_work":                 ("entity0, entity1", "a recording of a work"),
    "l_artist_artist":                  ("entity0, entity1", "artist to artist: membership, collaboration, family"),
    "l_artist_release_group":           ("entity0, entity1", "artist to release group"),
}

# Which archive each table comes out of. Everything not named here is in mbdump.tar.bz2; tags are
# counted rather than stored raw, so they are in the derived export.
DERIVED = {"tag", "artist_tag", "label_tag", "recording_tag", "release_group_tag"}

TYPES = [
    (r"^SERIAL$",                    "Int32"),
    (r"^BIGSERIAL$",                 "Int64"),
    (r"^INTEGER$",                   "Int32"),
    (r"^SMALLINT$",                  "Int16"),
    (r"^INT$",                       "Int32"),
    (r"^BIGINT$",                    "Int64"),
    (r"^BOOLEAN$",                   "Bool"),
    (r"^UUID$",                      "UUID"),
    (r"^CHAR(ACTER)?\(\d+\)$",       "String"),
    (r"^DATE$",                      "Date32"),
    (r"^TIME\b.*$",                  "String"),
    (r"^VARCHAR(\(\d+\))?$",         "String"),
    (r"^TEXT$",                      "String"),
    (r"^TIMESTAMP.*$",               "DateTime64(6, 'UTC')"),
    (r"^INTERVAL.*$",                "String"),
    (r"^JSONB?$",                    "String"),
    (r"^POINT$",                     "String"),
]


UNMAPPED = set()


def ch_type(pg):
    """Postgres type to ClickHouse type. MusicBrainz declares a few of its own enum and domain types;
    COPY writes those as their label text, so String is both the fallback and the right answer."""
    if pg.endswith("[]"):
        return f"Array({ch_type(pg[:-2])})"
    for pat, t in TYPES:
        if re.match(pat, pg, re.I):
            return t
    UNMAPPED.add(pg)
    return "String"


def parse(ddl):
    """CreateTables.sql, into {table: [(column, ClickHouse type)]}."""
    ddl = re.sub(r"--[^\n]*", "", ddl)
    out = {}
    for m in re.finditer(r"CREATE TABLE\s+([a-z_0-9.]+)\s*\(", ddl, re.I):
        body = balanced(ddl, m.end() - 1)
        cols = []
        for item in split_top_level(body):
            item = " ".join(item.split())          # a definition may wrap over several lines
            if not item or item.upper().startswith(
                    ("CONSTRAINT", "CHECK", "PRIMARY KEY", "FOREIGN KEY", "UNIQUE", "EXCLUDE", "LIKE")):
                continue
            c = re.match(r"([a-z_0-9]+)\s+(.+)$", item, re.I)
            if not c:
                continue
            col, rest = c.group(1), c.group(2)
            # The type is whatever precedes NOT NULL / DEFAULT / CHECK / REFERENCES.
            pg = re.split(r"\s+(?:NOT\s+NULL|NULL|DEFAULT|CHECK|REFERENCES|COLLATE|GENERATED)\b",
                          rest, maxsplit=1, flags=re.I)[0].strip()
            nullable = not re.search(r"\bNOT\s+NULL\b", rest, re.I) and not pg.upper().endswith("SERIAL")
            t = ch_type(pg)
            cols.append((col, f"Nullable({t})" if nullable else t))
        out[m.group(1)] = cols
    return out


def balanced(s, open_paren):
    """The text inside the parentheses starting at s[open_paren]. A CREATE TABLE body cannot be found
    by looking for the next '\n);' - a table whose last line is a CHECK ends in ')));' instead, and a
    non-greedy match then runs on into the following table."""
    depth = 0
    for i in range(open_paren, len(s)):
        if s[i] == "(":
            depth += 1
        elif s[i] == ")":
            depth -= 1
            if depth == 0:
                return s[open_paren + 1:i]
    raise SystemExit("unbalanced parentheses in the DDL")


def split_top_level(body):
    """Split a CREATE TABLE body on the commas that separate definitions, not the ones inside
    CHECK (...) or VARCHAR(255)."""
    items, depth, start = [], 0, 0
    for i, c in enumerate(body):
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif c == "," and depth == 0:
            items.append(body[start:i])
            start = i + 1
    items.append(body[start:])
    return items


def main():
    ddl = open(sys.argv[1]).read() if len(sys.argv) > 1 else \
        urllib.request.urlopen(DDL_URL, timeout=120).read().decode()
    schema = parse(ddl)
    for table, (order_by, what) in TABLES.items():
        cols = schema.get(table)
        if not cols:
            raise SystemExit(f"{table} is not in the DDL any more")
        name = f"musicbrainz_{table}"
        uuid = subprocess.run([os.path.join(HERE, "..", "lib", "table-uuid.sh"), name],
                              capture_output=True, text=True, check=True).stdout.strip()
        width = max(len(c) for c, _ in cols) + 2
        body = ",\n".join(f"    {c:<{width}}{t}" for c, t in cols)
        sql = (f"-- MusicBrainz `{table}`: {what}.\n"
               f"-- Generated by musicbrainz/generate-tables.py from the upstream CreateTables.sql.\n"
               f"ATTACH TABLE datasets.{name} UUID '{uuid}'\n(\n{body}\n)\n"
               f"ENGINE = MergeTree\nORDER BY ({order_by})\n"
               f"SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', "
               f"refresh_parts_interval = 21600;\n")
        open(os.path.join(HERE, f"{name}.sql"), "w").write(sql)
    # The loader reads its table lists from here rather than repeating them. They were repeated once,
    # and `track` - the largest table in the export - was in one list and not the other, so it silently
    # never loaded.
    core = [t for t in TABLES if t not in DERIVED]
    derived = [t for t in TABLES if t in DERIVED]
    with open(os.path.join(HERE, "tables.sh"), "w") as f:
        f.write("# Generated by musicbrainz/generate-tables.py. Do not edit.\n")
        f.write("MB_CORE_TABLES=(\n    " + "\n    ".join(core) + "\n)\n")
        f.write("MB_DERIVED_TABLES=(" + " ".join(derived) + ")\n")

    print(f"{len(TABLES)} table definitions written, {len(core)} core and {len(derived)} derived")
    if UNMAPPED:
        print("read as String: " + ", ".join(sorted(UNMAPPED)))


if __name__ == "__main__":
    main()
