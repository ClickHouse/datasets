-- The biggest functions in Debian, by symbol size. They are the longest stretches of machine
-- code with a single name, across every symbol table of every ELF object.
--
-- st_size of a FUNC symbol is the length of its code in bytes, as the compiler wrote it. The
-- giants are generated, not written: GT.M's type-table initialisers at 8 MB, Intel MKL's sparse
-- kernels (one per instruction set), IfcOpenShell's IFC schema builders, mypyc's compiled
-- Python. The same function in several objects (a static library and the shared one built from
-- it, several architectures) is counted once, at its largest. demangle() turns the C++ names
-- back into source; it needs allow_introspection_functions.
SELECT
    name,
    max(size) AS bytes,
    formatReadableSize(bytes) AS readable,
    uniqExact(sha256) AS objects
FROM debian_binary_elf_symbols
WHERE type = 'FUNC' AND section != 'UND' AND size > 200000 AND name != ''
GROUP BY name
ORDER BY bytes DESC
LIMIT 1000;
