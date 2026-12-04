-- Which packages still import the C library's notorious functions. They are gets, which C11
-- removed because it cannot be used safely, and the unbounded string and format functions code
-- audits flag first.
--
-- Read from .dynsym: an undefined symbol is a call the program makes into a shared library.
-- An import is not a bug - strcpy into a buffer the code just sized is fine - but it is where an
-- audit starts, and the list per function says how much of the archive one would have to read.
-- On 2026-12-03 strcpy was imported by 7,305 packages and gets by two. Under _FORTIFY_SOURCE many
-- of these calls become __strcpy_chk and friends, which is what the fortified column of query 15
-- counts.
--
-- This reads the name of every one of the 528 million symbols, a few minutes. A single rare name
-- is cheaper: the bloom filter on `name` skips the granules that cannot hold it.
SELECT
    s.name AS function,
    uniqExact(f.package) AS packages,
    uniqExact(s.sha256) AS binaries,
    arrayStringConcat(arraySlice(arraySort(groupUniqArray(f.package)), 1, 8), ', ') AS some_packages
FROM debian_binary_elf_symbols AS s
INNER JOIN
(
    SELECT DISTINCT sha256, package FROM debian_binary_files
    WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
) AS f USING (sha256)
WHERE s.table = '.dynsym' AND s.section = 'UND'
  AND s.name IN ('gets', 'strcpy', 'strcat', 'sprintf', 'vsprintf', 'system', 'popen',
                 'mktemp', 'tmpnam', 'tempnam', 'rand', 'alloca')
GROUP BY function
ORDER BY packages DESC;
