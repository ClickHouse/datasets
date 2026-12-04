# Splits a plain-text pg_dump into one file per COPY block.
#
#   awk -v out=<dir> -f split.awk docker_dataset.sql
#
# For every `COPY public.<table> (<columns>) FROM stdin;` it writes <dir>/<table>.tsv with the
# block's rows exactly as pg_dump wrote them (PostgreSQL's COPY text format, which ClickHouse reads
# as TabSeparated: \N is NULL, and \\ \t \n \r \b \f \v are the same escapes), <dir>/<table>.columns
# with the column list one per line, and <dir>/<table>.rows with the row count. The block ends at
# a line holding only `\.`. Everything outside COPY blocks (DDL, sequences, indexes) is skipped.
# A table seen twice, or a block that never ends, stops the split with a non-zero exit.
/^COPY public\.[a-z_]+ \(.*\) FROM stdin;$/ {
    if (table != "") { print "COPY inside the block of " table > "/dev/stderr"; exit 2 }
    table = $2; sub(/^public\./, "", table)
    if (table in seen) { print "second COPY block for " table > "/dev/stderr"; exit 2 }
    seen[table] = 1
    cols = $0; sub(/^[^(]*\(/, "", cols); sub(/\) FROM stdin;$/, "", cols)
    n = split(cols, c, /, /)
    file = out "/" table ".columns"
    for (i = 1; i <= n; i++) { col = c[i]; gsub(/"/, "", col); print col > file }
    close(file)
    rows = 0
    file = out "/" table ".tsv"
    next
}
table != "" && $0 == "\\." {
    close(file)
    print rows > (out "/" table ".rows"); close(out "/" table ".rows")
    table = ""
    next
}
table != "" { print > file; rows++ }
END {
    if (table != "") { print "the COPY block of " table " never ended" > "/dev/stderr"; exit 2 }
}
