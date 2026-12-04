-- The oldest glibc each binary would still run on. It is the highest GLIBC_ symbol version the
-- binary imports, from .gnu.version_r, over every dynamically linked x86-64 program and library.
--
-- A binary built against a new glibc only needs the new one if it calls something whose ABI
-- appeared or changed since, so most of the archive is held to its floor by a handful of
-- functions. `example` is one symbol that needs that version, from the symbol table.
WITH versions AS
(
    SELECT
        sha256,
        arrayReduce('max', arrayMap(v -> arrayMap(x -> toUInt32OrZero(x), splitByChar('.', substring(v.version, 7))),
                    arrayFilter(v -> startsWith(v.version, 'GLIBC_2.'), version_needs))) AS t,
        concat('GLIBC_', arrayStringConcat(t, '.')) AS newest
    FROM debian_binary_elf
    WHERE machine = 'X86_64' AND type IN ('DYN', 'EXEC') AND notEmpty(version_needs)
)
SELECT
    newest AS needs_at_least,
    count() AS binaries,
    bar(count(), 0, max(count()) OVER (), 40) AS share,
    any(e.example) AS example
FROM versions AS v
LEFT JOIN
(
    SELECT version, topK(1)(name)[1] AS example
    FROM debian_binary_elf_symbols
    WHERE table = '.dynsym' AND section = 'UND' AND startsWith(version, 'GLIBC_2.')
    GROUP BY version
) AS e ON e.version = v.newest
WHERE notEmpty(t)
GROUP BY newest, t
ORDER BY t;
