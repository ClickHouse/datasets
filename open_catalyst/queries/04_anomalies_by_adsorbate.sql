-- Which OC20 adsorbates do not stay where they were put.
--
-- The mapping flags every system with a heuristic: the adsorbate dissociated, desorbed (floated
-- off the surface), or the surface itself reconstructed. Large, floppy adsorbates fall apart; small
-- closed-shell molecules drift away. Every *CH*COH system carries flag 4: it was placed as CHCO with
-- a stray hydrogen far off in the cell.
SELECT
    ads_symbols AS adsorbate,
    count() AS systems,
    round(100 * countIf(anomaly = 1) / count(), 1) AS pct_dissociated,
    round(100 * countIf(anomaly = 2) / count(), 1) AS pct_desorbed,
    round(100 * countIf(anomaly = 3) / count(), 1) AS pct_reconstructed,
    round(100 * countIf(anomaly = 4) / count(), 1) AS pct_misplaced_chcoh,
    round(100 * countIf(anomaly != 0) / count(), 1) AS pct_any
FROM open_catalyst_systems
WHERE project = 'OC20'
GROUP BY adsorbate
ORDER BY pct_any DESC
LIMIT 1000;
