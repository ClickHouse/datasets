#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows debian_binary_packages 70000
assert_min_rows debian_binary_files 10000000
# (package, version, architecture): a binary can be in sid at two versions at once, and an
# arch:all package and an amd64 one of the same name and version are different .debs.
assert_unique debian_binary_packages "package, version, architecture"

# The two tables are two views of one load and have to agree.
assert_query "the package totals match the file inventory" "
    SELECT (SELECT sum(entries) FROM \`$DB\`.debian_binary_packages)
         = (SELECT count() FROM \`$DB\`.debian_binary_files)"
# A .deb that 404s was removed from the pool after the index was fetched; a few are normal for
# a load that takes hours. The loader refuses to swap above 200.
assert_query "nearly every .deb in the index was read" "
    SELECT countIf(entries = 0) < 200 FROM \`$DB\`.debian_binary_packages"
# Every .deb has both tarballs: dpkg-deb cannot build one without a control file, and a
# metapackage's data.tar is empty of files but still holds the ./ directory.
assert_query "every package that was read has a control and a data half" "
    SELECT count() = 0 FROM (
        SELECT package, version, architecture FROM \`$DB\`.debian_binary_files
        GROUP BY ALL HAVING countIf(member = 'control') = 0 OR countIf(member = 'data') = 0)"

# The 1 GiB cut, checked through content.size, which reads the offsets and not the bytes.
assert_query "content is the whole file, or exactly its first GiB" "
    SELECT countIf(type = 'file' AND length(content) != least(size, 1073741824)) = 0
       AND countIf(type != 'file' AND (length(content) != 0 OR size != 0)) = 0
       AND countIf(type = 'file' AND length(head) != least(size, 64)) = 0
    FROM \`$DB\`.debian_binary_files"
assert_query "the per-package truncation count matches the files" "
    SELECT (SELECT sum(truncated_files) FROM \`$DB\`.debian_binary_packages)
         = (SELECT countIf(size > length(content)) FROM \`$DB\`.debian_binary_files)"

# DPKG'S OWN WITNESS. control/md5sums is written by dh_md5sums at build time and lists the MD5 of
# every file the package installs; it was not produced by this loader, so it can catch content
# that is wrong in a way the loader's own SHA256 could not - an offset error, a short read, the
# right bytes under the wrong path. Checked on a hundred packages picked by hash (the sort key
# makes that a read of those packages and nothing else), files under the cut only.
assert_query "files match the MD5s dpkg recorded at build time, on a hundred packages" "
    WITH pick AS (
        SELECT package, version, architecture FROM \`$DB\`.debian_binary_packages
        WHERE entries > 0 AND bytes < 200000000 ORDER BY cityHash64(package, version) LIMIT 100),
    listed AS (
        SELECT package, version, architecture,
               concat('/', substring(l, 35)) AS file_path, substring(l, 1, 32) AS md5
        FROM \`$DB\`.debian_binary_files
        ARRAY JOIN splitByChar('\n', content) AS l
        WHERE (package, version, architecture) IN pick AND member = 'control' AND path = 'md5sums'
          AND length(l) > 34)
    SELECT count() > 1000 AND countIf(lower(hex(MD5(f.content))) != l.md5) = 0
    FROM listed AS l
    INNER JOIN (
        SELECT package, version, architecture, path AS file_path, content FROM \`$DB\`.debian_binary_files
        WHERE (package, version, architecture) IN pick AND member = 'data' AND type = 'file'
          AND size <= 1073741824) AS f
    USING (package, version, architecture, file_path)"

log "entries by type: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySort(x -> -x.2, groupArray((type, n)))), ', ')
    FROM (SELECT type, count() AS n FROM \`$DB\`.debian_binary_files GROUP BY type)")"
log "ELF objects: $(ch_query "
    SELECT formatReadableQuantity(countIf(startsWith(head, '\x7fELF'))) FROM \`$DB\`.debian_binary_files")"
log "setuid/setgid files: $(ch_query "
    SELECT count() FROM \`$DB\`.debian_binary_files
    WHERE member = 'data' AND type = 'file' AND bitAnd(mode, 3072) != 0")"
monitor_finish
