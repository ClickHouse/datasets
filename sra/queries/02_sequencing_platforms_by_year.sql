-- The history of sequencing technology, as the archive recorded it: bases deposited per year by
-- platform. 454 and SOLiD rise and vanish; Illumina takes over; long reads (PacBio, Oxford
-- Nanopore) climb from the late 2010s.
SELECT
    toYear(releasedate) AS year,
    formatReadableQuantity(sum(mbases) * 1e6) AS total_bases,
    round(sumIf(mbases, platform = 'ILLUMINA') / sum(mbases) * 100, 1) AS illumina_pct,
    round(sumIf(mbases, platform = 'LS454') / sum(mbases) * 100, 1) AS ls454_pct,
    round(sumIf(mbases, platform = 'ABI_SOLID') / sum(mbases) * 100, 1) AS solid_pct,
    round(sumIf(mbases, platform = 'PACBIO_SMRT') / sum(mbases) * 100, 1) AS pacbio_pct,
    round(sumIf(mbases, platform = 'OXFORD_NANOPORE') / sum(mbases) * 100, 1) AS nanopore_pct,
    round(sumIf(mbases, platform = 'BGISEQ') / sum(mbases) * 100, 1) AS bgi_pct
FROM datasets.sra_runs
WHERE releasedate >= '2008-01-01'
GROUP BY year
ORDER BY year;
