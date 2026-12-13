-- Assemblies that were taken out of the archive, and why. An accession in a paper from 2015 can
-- point at one of these; the reason is usually contamination or a mis-identified organism, and
-- occasionally the submitter simply replaced it.
SELECT
    arrayJoin(splitByString('; ', excluded_from_refseq)) AS reason,
    count() AS assemblies,
    min(asm_not_live_date) AS earliest,
    max(asm_not_live_date) AS latest
FROM ncbi_assemblies
WHERE historical AND excluded_from_refseq NOT IN ('', 'na')
GROUP BY reason ORDER BY assemblies DESC LIMIT 1000;
