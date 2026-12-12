-- Log4Shell, day by day, as the model learned what it was.
--
--     CVE-2021-44228 - published 2021-12-10, and for a fortnight the most important
--     vulnerability in the world.
--
-- This is what the EPSS history is for. A single day's score is a fact about a model run; the
-- series is the story - how quickly the forecast moved after disclosure, and how it has decayed
-- since.
--
-- WATCH FOR model_version CHANGING. EPSS is retrained periodically and a retraining moves every
-- score at once, so a step in this series on a date where model_version also changes is the
-- model changing its mind about the world, not the world changing.
SELECT
    score_date,
    epss,
    percentile,
    model_version
FROM cve_epss
WHERE cve_id = 'CVE-2021-44228'
ORDER BY score_date
FORMAT Chart
SETTINGS chart_series = 'model_version', chart_y = 'epss';
