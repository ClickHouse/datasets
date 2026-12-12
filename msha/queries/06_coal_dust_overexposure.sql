-- Black lung dust, year by year: valid respirable coal dust samples and the share above the
-- limit. The limit fell from 2.0 to 1.5 mg/m3 on 1 August 2016 under the 2014 dust rule, which also
-- brought in the Continuous Personal Dust Monitor - so the sample count jumps and the yardstick
-- moves in the same year. Voided samples are excluded; the median, because a handful of
-- recorded concentrations are in the hundreds of thousands.
SELECT
    toYear(smp_taken_dt) AS year,
    count() AS samples,
    countIf(smp_cpdm_file_name != '') AS cpdm_samples,
    round(median(conc), 3) AS median_mg_m3,
    round(100 * countIf(conc > 2.0) / count(), 2) AS pct_over_2_0,
    round(100 * countIf(conc > 1.5) / count(), 2) AS pct_over_1_5
FROM datasets.msha_coal_dust_samples
WHERE void_cd = '?' AND conc IS NOT NULL AND smp_taken_dt IS NOT NULL
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'pct_over_2_0, pct_over_1_5';
