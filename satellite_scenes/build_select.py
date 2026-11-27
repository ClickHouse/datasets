#!/usr/bin/env python3
"""Build the INSERT for one Planetary Computer export file.

    build_select.py <db> <table> <url> <file> <last_modified> <table columns tsv> <file columns>
                    <ignored properties> < mapping

The mapping (stdin) is "target<TAB>source<TAB>expression" lines, {} standing for the source
column. The table columns file is system.columns' (name, type) of the target table; the file
columns file is the Parquet file's top-level column names, one per line.

Prints two lines: the INSERT statement, and a ClickHouse array literal of the file's properties
that the mapping does not use (for the ledger's unknown_columns).

A source column the file does not have becomes NULL in a Nullable target and [] in an Array one;
anywhere else it is an error, because the alternative - the type's default - is a plausible
value that is wrong. Every value is CAST to the target's exact type, so the INSERT can be checked
by name against the table and nothing is converted implicitly.
"""
import sys


def q(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"


def main():
    db, table, url, file, lm, types_f, have_f, ignored = sys.argv[1:9]
    types = {}
    for line in open(types_f):
        name, typ = line.rstrip("\n").split("\t", 1)
        types[name] = typ
    have = {l.rstrip("\n") for l in open(have_f) if l.strip()}
    mapping = [l.rstrip("\n").split("\t") for l in sys.stdin if l.strip()]
    if any(len(m) != 3 for m in mapping):
        sys.exit("malformed mapping line")

    targets = [m[0] for m in mapping]
    unmapped = set(types) - set(targets) - {"source_file", "exported_at"}
    unknown_targets = set(targets) - set(types)
    if unmapped or unknown_targets or len(targets) != len(set(targets)):
        sys.exit(f"{table}: the mapping does not match the table: columns without a mapping "
                 f"{sorted(unmapped)}, mappings without a column {sorted(unknown_targets)}")

    exprs = []
    for target, source, expr in mapping:
        t = types[target]
        if source in have:
            e = expr.replace("{}", "`" + source + "`")
            exprs.append(f"CAST({e} AS {t}) AS `{target}`")
        elif t.startswith("Nullable("):
            exprs.append(f"CAST(NULL AS {t}) AS `{target}`")
        elif t.startswith("Array("):
            exprs.append(f"CAST([] AS {t}) AS `{target}`")
        else:
            sys.exit(f"{file}: has no {source}, which {target} ({t}) requires")
    exprs.append(f"CAST({q(file)} AS LowCardinality(String)) AS source_file")
    exprs.append(f"toDateTime({q(lm)}, 'UTC') AS exported_at")

    cols = ", ".join(f"`{c}`" for c in targets + ["source_file", "exported_at"])
    insert = (f"INSERT INTO `{db}`.`{table}` ({cols}) SELECT " + ", ".join(exprs)
              + f" FROM url({q(url)}, Parquet)")
    unknown = sorted(have - {m[1] for m in mapping} - set(ignored.split()))
    print(insert.replace("\n", " "))
    print("[" + ",".join(q(u) for u in unknown) + "]")


if __name__ == "__main__":
    main()
