-- The tracing probes compiled into Debian's binaries. Every SystemTap/USDT probe point, by
-- provider, is decoded from the raw bytes of the ELF notes.
--
-- A USDT probe is a nop in the code and a note in .note.stapsdt saying where it is; bpftrace,
-- perf and SystemTap attach to it by name (usdt:/usr/lib/.../libc.so.6:libc:memory_malloc_retry)
-- with no recompiling. The note's description is three addresses - the probe, the base, the
-- semaphore - followed by provider, name and argument format as NUL-terminated strings, so for
-- a 64-bit object the strings start at byte 25. `probes` counts distinct (provider, name) pairs;
-- `binaries` the objects that carry at least one of them.
SELECT
    provider,
    uniqExact(probe) AS probes,
    uniqExact(n.sha256) AS binaries,
    arrayStringConcat(arraySlice(arraySort(groupUniqArray(probe)), 1, 6), ', ') AS some_probes
FROM
(
    SELECT
        sha256,
        splitByChar('\0', substring(description, if(e.class = 64, 25, 13))) AS parts,
        parts[1] AS provider,
        parts[2] AS probe
    FROM debian_binary_elf_notes AS n
    INNER JOIN (SELECT sha256, class FROM debian_binary_elf) AS e USING (sha256)
    WHERE n.owner = 'stapsdt' AND n.type = 3
) AS n
GROUP BY provider
ORDER BY binaries DESC
LIMIT 1000;
