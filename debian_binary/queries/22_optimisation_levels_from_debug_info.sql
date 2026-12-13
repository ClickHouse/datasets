-- How the code with debug information was compiled. The optimisation level and language of every
-- DWARF compilation unit come from its DW_AT_producer.
--
-- GCC records its command line in the producer string, so the flags a unit was built with are
-- in the binary itself. Where more than one -O is given the last one wins, which is what the
-- regular expression takes. Only some of the archive has debug information at all - static
-- libraries, -dbg packages, unstripped programs - so this is a sample of the archive, not the
-- whole of it.
SELECT
    language,
    optimisation,
    count() AS units,
    uniqExact(sha256) AS objects
FROM
(
    SELECT
        language,
        sha256,
        extractAll(producer, ' -O(\\w*)') AS levels,
        if(empty(levels), '(no -O)', concat('-O', levels[-1])) AS optimisation
    FROM debian_binary_elf_dwarf_units
    WHERE producer LIKE 'GNU %'
)
GROUP BY language, optimisation
ORDER BY units DESC
LIMIT 1000;
