# split.awk: splits a mysqldump into one file per table, keeping only the tables named in `keep`
# (a space-separated list passed with -v keep=...), each piped through zstd into <dir>/<table>.sql.zst.
#
#   pigz -dc dump.sql.gz | awk -v dir=out -v keep="entries atoms" -f split.awk
#
# A table's section starts at mysqldump's "-- Table structure for table `name`" comment and runs to
# the next one; it holds the DROP/CREATE TABLE and the INSERTs, which is exactly what ClickHouse's
# MySQLDump input format reads. Lines of other tables are skipped without being copied anywhere, so
# the 94 GB of densities of states cost one read and no disk.
BEGIN {
    n = split(keep, k, " ")
    for (i = 1; i <= n; i++) want[k[i]] = 1
    out = ""
}
/^-- Table structure for table `/ {
    if (out != "") close(out)
    name = $0
    sub(/^-- Table structure for table `/, "", name)
    sub(/`.*$/, "", name)
    out = (name in want) ? ("zstd -q -1 -T2 -o " dir "/" name ".sql.zst") : ""
    if (out != "") seen[name] = 1
}
out != "" { print | out }
END {
    if (out != "") close(out)
    for (t in want) if (!(t in seen)) { print "split.awk: table not in the dump: " t > "/dev/stderr"; bad = 1 }
    exit bad
}
