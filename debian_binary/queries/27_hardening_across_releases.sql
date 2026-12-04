-- How hardened Debian's programs were, release by release. checksec for every executable in
-- /bin, /sbin, /usr/bin and /usr/sbin, the same columns as query 15 over sid.
--
-- An ELF object is described once, by its bytes, in debian_binary_elf; a release's files point
-- at it by sha256. Debian was ELF from its first release: buzz's /bin/ls is an ELF binary for libc5.
SELECT
    f.release AS release,
    any(p.release_date) AS released,
    any(f.architecture) AS arch,
    count() AS programs,
    round(avg(e.pie) * 100, 1) AS pie_pct,
    round(avg(e.relro = 'full') * 100, 1) AS full_relro_pct,
    round(avg(e.relro != 'none') * 100, 1) AS any_relro_pct,
    round(avg(e.stack_protector) * 100, 1) AS stack_protector_pct,
    round(avg(notEmpty(e.fortified)) * 100, 1) AS fortified_pct,
    round(avg(e.stack != 'RW') * 100, 1) AS exec_or_missing_stack_pct,
    bar(avg(e.pie), 0, 1, 20) AS pie
FROM
(
    SELECT DISTINCT release, architecture, package, version, sha256
    FROM debian_binary_release_files
    WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
      AND match(path, '^/(usr/)?s?bin/')
) AS f
INNER JOIN debian_binary_elf AS e ON e.sha256 = f.sha256
INNER JOIN debian_binary_release_packages AS p USING (release, package, version, architecture)
WHERE e.type IN ('EXEC', 'DYN') AND e.interpreter != ''
GROUP BY release
ORDER BY released
