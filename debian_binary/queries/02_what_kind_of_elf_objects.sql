-- What kind of machine code a Linux distribution is made of. Every ELF object in the archive,
-- classified from its header without reading the file.
--
-- `head` is the first 64 bytes of each file - exactly an ELF64 header - so this reads 64 bytes
-- per file rather than the 700 GB of content. e_type is the 16-bit little-endian field at
-- offset 16: 1 relocatable (.o, kernel modules), 2 a fixed-address executable, 3 a shared object -
-- which is also what a position-independent executable is, so the PIE programs in /usr/bin
-- are counted with the libraries; the path tells them apart.
-- e_machine at offset 18 is the instruction set: 62 is x86-64, but arch:all packages carry
-- firmware and cross-toolchain files for many others. Both fields are in the byte order the
-- header declares at offset 5, and the big-endian ones (PowerPC, s390x, MIPS) need swapping.
SELECT
    class,
    transform(e_type, [1, 2, 3, 4], ['relocatable', 'executable', 'shared object / PIE', 'core'],
              'other') AS kind,
    transform(e_machine,
              [3, 8, 20, 21, 22, 40, 43, 62, 183, 243, 247, 258, 36902],
              ['i386', 'MIPS', 'PowerPC', 'PowerPC64', 's390', 'ARM', 'SPARC64', 'x86-64', 'AArch64',
               'RISC-V', 'BPF', 'LoongArch', 'Alpha'],
              toString(e_machine)) AS machine,
    count() AS files,
    formatReadableSize(sum(size)) AS bytes,
    uniqExact(package) AS packages
FROM
(
    SELECT
        package,
        size,
        if(reinterpretAsUInt8(substring(head, 5, 1)) = 2, 'ELF64', 'ELF32') AS class,
        reinterpretAsUInt8(substring(head, 6, 1)) = 2 AS big_endian,
        if(big_endian, byteSwap(reinterpretAsUInt16(substring(head, 17, 2))),
                       reinterpretAsUInt16(substring(head, 17, 2))) AS e_type,
        if(big_endian, byteSwap(reinterpretAsUInt16(substring(head, 19, 2))),
                       reinterpretAsUInt16(substring(head, 19, 2))) AS e_machine
    FROM debian_binary_files
    WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
)
GROUP BY class, kind, machine
ORDER BY files DESC
LIMIT 1000;
