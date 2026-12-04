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

# THE STABLE RELEASES. The same checks, per release: each release is its own load and its own
# partition, so a total that agrees overall could still hide two releases that disagree.
assert_min_rows debian_binary_release_packages 400000
assert_unique debian_binary_release_packages "release, package, version, architecture"
assert_query "all eighteen stable releases are loaded" "
    SELECT uniqExact(release) = 18 FROM \`$DB\`.debian_binary_release_packages"
assert_query "the package totals match the file inventory, release by release" "
    SELECT count() = 0 FROM (
        SELECT release, sum(entries) AS n FROM \`$DB\`.debian_binary_release_packages GROUP BY release) AS p
    FULL OUTER JOIN (
        SELECT release, count() AS n FROM \`$DB\`.debian_binary_release_files GROUP BY release) AS f
    USING (release)
    WHERE p.n != f.n"
# buzz is 38 short: the archive no longer has them (manpages, procmail, emacs-el, ...).
assert_query "nearly every .deb of every release was read" "
    SELECT max(c) < 200 FROM (
        SELECT countIf(entries = 0) AS c FROM \`$DB\`.debian_binary_release_packages GROUP BY release)"
assert_query "every release package that was read has a control and a data half" "
    SELECT count() = 0 FROM (
        SELECT release, package, version, architecture FROM \`$DB\`.debian_binary_release_files
        GROUP BY ALL HAVING countIf(member = 'control') = 0 OR countIf(member = 'data') = 0)"
# md5sums is in nearly every package from hamm (1998) on; the older ones simply contribute no
# lines, so a hundred packages across all releases still check thousands of files.
assert_query "release files match the MD5s dpkg recorded at build time, on a hundred packages" "
    WITH pick AS (
        SELECT release, package, version, architecture FROM \`$DB\`.debian_binary_release_packages
        WHERE entries > 0 AND bytes < 200000000 ORDER BY cityHash64(release, package, version) LIMIT 100),
    listed AS (
        SELECT release, package, version, architecture,
               concat('/', trimLeft(substring(l, 35), './')) AS file_path, substring(l, 1, 32) AS md5
        FROM \`$DB\`.debian_binary_release_files
        ARRAY JOIN splitByChar('\n', content) AS l
        WHERE (release, package, version, architecture) IN pick AND member = 'control' AND path = 'md5sums'
          AND length(l) > 34)
    SELECT count() > 1000 AND countIf(lower(hex(MD5(f.content))) != l.md5) = 0
    FROM listed AS l
    INNER JOIN (
        SELECT release, package, version, architecture, path AS file_path, content
        FROM \`$DB\`.debian_binary_release_files
        WHERE (release, package, version, architecture) IN pick AND member = 'data' AND type = 'file'
          AND size <= 1073741824) AS f
    USING (release, package, version, architecture, file_path)"

# THE ELF TABLES. One row per distinct object, and every ELF file and every ELF archive member
# has one.
assert_min_rows debian_binary_elf 1400000
assert_unique debian_binary_elf "sha256"
assert_query "every ELF file has its debian_binary_elf row" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT sha256 FROM \`$DB\`.debian_binary_files
        WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF'))
    WHERE sha256 NOT IN (SELECT sha256 FROM \`$DB\`.debian_binary_elf)"
assert_query "every ELF member of an archive has its debian_binary_elf row" "
    SELECT count() = 0 FROM \`$DB\`.debian_binary_archive_members
    WHERE kind = 'elf' AND sha256 NOT IN (SELECT sha256 FROM \`$DB\`.debian_binary_elf)"
# AN INDEPENDENT READING. The parser is pyelftools; this is SQL on the raw header bytes in
# debian_binary_files.head, for every 64-bit little-endian ELF file: e_entry at 24, e_phnum at
# 56, e_shnum at 60. e_shnum 0 means extended numbering, which only the parser follows.
assert_query "the ELF header fields agree with the raw bytes" "
    SELECT count() > 100000 AND countIf(
               e.entry != reinterpretAsUInt64(substring(f.head, 25, 8))
            OR e.segments != reinterpretAsUInt16(substring(f.head, 57, 2))
            OR (reinterpretAsUInt16(substring(f.head, 61, 2)) != 0
                AND e.sections != reinterpretAsUInt16(substring(f.head, 61, 2)))) = 0
    FROM (SELECT DISTINCT sha256, head FROM \`$DB\`.debian_binary_files
          WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF\x02\x01')
            AND length(head) = 64) AS f
    INNER JOIN \`$DB\`.debian_binary_elf AS e USING (sha256)"
# The detail tables against each other: a symbol table section holds size / entry_size symbols.
assert_query "every complete symbol table has as many rows as its section has entries" "
    SELECT countIf(s.n != intDiv(x.size, x.entry_size)) = 0
    FROM (SELECT sha256, name, size, entry_size FROM \`$DB\`.debian_binary_elf_sections
          WHERE type IN ('SYMTAB', 'DYNSYM') AND entry_size > 0) AS x
    INNER JOIN (SELECT sha256, table AS name, count() AS n FROM \`$DB\`.debian_binary_elf_symbols
                GROUP BY ALL) AS s USING (sha256, name)
    INNER JOIN (SELECT sha256 FROM \`$DB\`.debian_binary_elf WHERE error = '' AND NOT truncated) USING (sha256)"
# The loader refuses to swap above 1%; DWARF that pyelftools cannot relocate does not count.
assert_query "under 1% of ELF objects have errors other than DWARF" "
    SELECT countIf(error != '' AND NOT startsWith(error, 'dwarf:')) < count() / 100
    FROM \`$DB\`.debian_binary_elf"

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
