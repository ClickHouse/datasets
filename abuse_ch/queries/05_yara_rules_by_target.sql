-- What the YARAhub rules are written to catch, by the file type their conditions test for: about
-- a third check for a Windows PE header (the pe module or the MZ magic), a few dozen for ELF, and
-- the rest match content in any file - scripts, documents, memory dumps. Dates are the authors'
-- own `date` meta, where it is a plain YYYY-MM-DD.
SELECT
    multiIf(has(imports, 'pe') OR source LIKE '%uint16(0) == 0x5A4D%' OR source LIKE '%uint16(0)==0x5A4D%', 'Windows PE',
            has(imports, 'elf') OR source LIKE '%0x464c457f%', 'ELF (Linux, IoT)',
            has(imports, 'dotnet'), '.NET',
            'other or any file') AS target,
    count() AS rules,
    minIf(date, match(date, '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')) AS earliest,
    maxIf(date, match(date, '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')) AS latest
FROM datasets.abuse_ch_yara_rules
GROUP BY target
ORDER BY rules DESC
