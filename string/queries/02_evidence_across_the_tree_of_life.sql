-- What STRING's networks rest on, by domain of life: the share of high-confidence links that have
-- direct experimental evidence in the organism itself, against those carried over by homology.
SELECT
    s.domain,
    count() AS high_confidence_links,
    round(countIf(l.experiments > 0) / high_confidence_links * 100, 2) AS pct_own_experiments,
    round(countIf(l.experiments_transferred > 0) / high_confidence_links * 100, 2) AS pct_transferred_experiments,
    round(countIf(l.textmining > 0) / high_confidence_links * 100, 2) AS pct_textmining
FROM datasets.string_links AS l
INNER JOIN datasets.string_species AS s USING (tax_id)
WHERE l.combined_score >= 700
GROUP BY s.domain;
