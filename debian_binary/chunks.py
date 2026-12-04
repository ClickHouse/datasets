#!/usr/bin/env python3
"""Bookkeeping for debian_binary's chunked load, kept out of lib.sh's quoting.

    chunks.py sample  <manifest> <n>                  every (len/n)-th line, for DEB_LIMIT
    chunks.py cut     <manifest> <dir> <bytes>        <dir>/c00000.jsonl ... by cumulative .deb size
    chunks.py keys    <chunk>                         a SQL tuple list of (package, version, arch)
    chunks.py entries <summary>...                    the rows the summaries say were written
    chunks.py missing <summary>...                    how many .debs did not load (examples on stderr)
    chunks.py merge   <packages.jsonl> <summary>...   the package rows with what was read filled in
"""
import json
import os
import sys


def lines(paths):
    for p in paths:
        with open(p, encoding="utf-8") as f:
            for l in f:
                if l.strip():
                    yield json.loads(l)


def sql(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"


def main():
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "sample":
        rows = open(args[0], encoding="utf-8").readlines()
        step = max(1, len(rows) // int(args[1]))
        sys.stdout.write("".join(rows[::step]))
    elif cmd == "cut":
        out, cap = args[1], int(args[2])
        n = acc = 0
        f = None
        with open(args[0], encoding="utf-8") as src:
            for l in src:
                if f is None or acc >= cap:
                    if f:
                        f.close()
                    f = open(os.path.join(out, "c%05d.jsonl" % n), "w", encoding="utf-8")
                    n, acc = n + 1, 0
                f.write(l)
                acc += json.loads(l)["size"]
        if f:
            f.close()
    elif cmd == "keys":
        print(",".join("(%s,%s,%s)" % (sql(d["package"]), sql(d["version"]), sql(d["architecture"]))
                       for d in lines(args)))
    elif cmd == "entries":
        print(sum(d.get("entries", 0) for d in lines(args)))
    elif cmd == "missing":
        bad = [d for d in lines(args) if d.get("error")]
        for d in bad[:20]:
            print("  %s: %s" % (d["filename"], d["error"]), file=sys.stderr)
        print(len(bad))
    elif cmd == "merge":
        got = {d["filename"]: d for d in lines(args[1:])}
        for r in lines(args[:1]):
            d = got.get(r["filename"])
            ok = d is not None and not d.get("error")
            r["deb_members"] = d["members"] if ok else []
            # The indexes before sarge (2005) carry no SHA256; fetch.py measured it.
            if ok and not r.get("deb_sha256"):
                r["deb_sha256"] = d.get("sha256", "")
            for k, c in (("entries", "entries"), ("files", "files"), ("bytes", "bytes"),
                         ("truncated_files", "truncated")):
                r[k] = d[c] if ok else 0
            sys.stdout.write(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n")
    else:
        sys.exit("unknown command " + cmd)


if __name__ == "__main__":
    main()
