-- How hardened Debian's programs are: checksec for every executable in /usr/bin and /usr/sbin.
-- Each column is the share of the programs that have that protection, read from the ELF
-- headers, the dynamic section and the GNU property note.
--
-- On 2026-12-03, of 29,394 programs: 86.5% PIE, 64.9% full RELRO (BIND_NOW is not a default
-- of dpkg-buildflags, so a third of the archive stops at partial), 77.5% with the stack
-- protector and 63.3% fortified - those two show only where the code calls something they
-- protect, so they are floors. An executable stack or a text relocation is down to a few dozen.
--
-- CET is 0%. The linker marks a program IBT/SHSTK only when every object it links carries the
-- marking, and almost none survive: 54.5% of the archive's x86-64 .o files are built for CET,
-- against 233 of 104,816 shared objects and 1 of 6,434 static executables.
SELECT
    count() AS programs,
    round(avg(pie) * 100, 1) AS pie_pct,
    round(avg(relro = 'full') * 100, 1) AS full_relro_pct,
    round(avg(stack_protector) * 100, 1) AS stack_protector_pct,
    round(avg(notEmpty(fortified)) * 100, 1) AS fortified_pct,
    round(avg(has(properties, 'x86_feature_1_and:IBT,SHSTK')) * 100, 1) AS cet_pct,
    round(avg(stack != 'RW') * 100, 2) AS executable_or_missing_stack_pct,
    round(avg(textrel) * 100, 2) AS textrel_pct,
    countIf(go_version != '') AS go_programs
FROM debian_binary_elf
WHERE sha256 IN (
    SELECT sha256 FROM debian_binary_files
    WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
      AND (startsWith(path, '/usr/bin/') OR startsWith(path, '/usr/sbin/')))
  AND machine = 'X86_64' AND type IN ('EXEC', 'DYN') AND interpreter != '';
