"""The server's canonical form of every published definition, without touching the remote disks.

    lib/publish-canon.py <canon.sql> <workdir>      prints the directory holding <table>.sql files

lib/publish.sh compares what it would publish against what is published, and the published files
are ClickHouse's own rendering of each statement (`ATTACH TABLE _ UUID ...`, types and codecs
normalised - Decimal64(2) -> Decimal(18, 2), Delta -> Delta(8), Enum values numbered - comments
dropped, index_granularity appended). Only the server produces that, so the statements have to
be executed. Executed as written, each ATTACH builds its table on its inline public disk, and
building a table loads its parts: about a second a table over the network, 28 minutes for the
1,731 of 2026-12-13. lazy_load_tables does not help; it applies to tables loaded from metadata,
not to an ATTACH query.

So each `disk = disk(...)` is swapped for `disk = 'default'` - a local disk, an empty table,
nothing to load - and the original expression, as clickhouse-format prints it, is put back into
the stored text afterwards. Everything else in the file is still the server's own rendering.
Measured: 21.6 s, and all 1,731 files byte-identical to the ones the remote-disk run produced."""
import re, subprocess, sys, os, glob
src, work = sys.argv[1], sys.argv[2]
sql = open(src).read()

def disk_exprs(text):
    """Every `disk = disk(...)` with balanced parentheses, in order."""
    out, i = [], 0
    while True:
        i = text.find("disk = disk(", i)
        if i < 0:
            return out
        j, depth, q = i + len("disk = disk("), 1, None
        while depth:
            ch = text[j]
            if q:
                if ch == "\\": j += 1
                elif ch == q: q = None
            elif ch in "'\"`": q = ch
            elif ch == "(": depth += 1
            elif ch == ")": depth -= 1
            j += 1
        out.append((i, j))
        i = j

spans = disk_exprs(sql)
local, last = [], 0
for i, j in spans:
    local.append(sql[last:i]); local.append("disk = 'default'"); last = j
local.append(sql[last:])
os.makedirs(work, exist_ok=True)
open(os.path.join(work, "local.sql"), "w").write("".join(local))
subprocess.run(["clickhouse", "local", "--path", os.path.join(work, "ch"), "--multiquery"],
               stdin=open(os.path.join(work, "local.sql")), check=True)

# the disk expressions as the server would print them: formatted, one per statement, in order
formatted = subprocess.run(["clickhouse", "format", "-n", "--show_secrets"], input=sql,
                           capture_output=True, text=True, check=True).stdout
by_table = {}
for stmt in formatted.split(";\n"):
    m = re.search(r"ATTACH (?:TABLE|DICTIONARY) (?:`?\w+`?\.)?`?(\w+)`?", stmt)
    d = disk_exprs(stmt)
    if m and d:
        by_table[m.group(1)] = stmt[d[0][0]:d[0][1]]
db_uuid = re.search(r"CREATE DATABASE [^\n]*? UUID '([0-9a-f-]+)'", sql).group(1)
dbdir = os.path.join(work, "ch", "store", db_uuid[:3], db_uuid)
for f in glob.glob(os.path.join(dbdir, "*.sql")):
    name = os.path.basename(f)[:-4]
    text = open(f).read()
    if "disk = 'default'" in text:
        if name not in by_table:
            sys.exit(f"{name}: no disk expression to put back")
        text = text.replace("disk = 'default'", by_table[name], 1)
        open(f, "w").write(text)
print(dbdir)
