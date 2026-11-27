-- How much of environmental protein space folds confidently? Structures by confidence band and
-- protein length - a whole-table aggregation over 774 million rows that reads three small columns.
SELECT
    multiIf(length < 100, '1. <100', length < 300, '2. 100-299', length < 600, '3. 300-599', '4. 600+') AS length_band,
    count() AS structures,
    round(countIf(plddt > 0.9) / structures * 100, 1) AS pct_very_high,
    round(countIf(plddt > 0.7 AND ptm > 0.7) / structures * 100, 1) AS pct_high_quality,
    round(countIf(plddt < 0.5) / structures * 100, 1) AS pct_low,
    round(countIf(is_fragment) / structures * 100, 1) AS pct_fragments
FROM datasets.esm_atlas_structures
GROUP BY length_band
ORDER BY length_band;
