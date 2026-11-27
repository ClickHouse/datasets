-- Do longer proteins fold less confidently? Mean pLDDT by sequence length, across all 241 million
-- Google DeepMind models - a whole-database aggregation that touches three numeric columns.
SELECT
    multiIf(len < 100, '1. <100', len < 200, '2. 100-199', len < 400, '3. 200-399',
            len < 800, '4. 400-799', len < 1600, '5. 800-1599', '6. 1600+') AS length_band,
    count() AS models,
    round(avg(mean_plddt), 1) AS avg_plddt,
    round(quantile(0.1)(mean_plddt), 1) AS p10,
    round(quantile(0.9)(mean_plddt), 1) AS p90
FROM
(
    SELECT sequence_end - sequence_start + 1 AS len, mean_plddt
    FROM datasets.alphafold_models
    WHERE provider = 'GDM'
)
GROUP BY length_band
ORDER BY length_band;
