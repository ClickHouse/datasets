-- Which neurotransmitter dominates each region of the hemibrain, from a prediction for every presynaptic site.
SELECT region, count() AS sites,
    round(100 * countIf(acetylcholine > 0.5) / sites, 1) AS acetylcholine_pct, round(100 * countIf(gaba > 0.5) / sites, 1) AS gaba_pct,
    round(100 * countIf(glutamate > 0.5) / sites, 1) AS glutamate_pct, round(100 * countIf(dopamine > 0.5) / sites, 1) AS dopamine_pct
FROM flyem_hemibrain_tbars
WHERE region != '<unspecified>'
GROUP BY region
ORDER BY sites DESC;
