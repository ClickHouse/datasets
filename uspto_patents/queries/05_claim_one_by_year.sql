-- How long the first claim is, by grant year. Claim 1 is usually the broadest claim and the one that
-- gets litigated; its length in words is a rough inverse measure of how much a patent covers, since
-- every word is a limitation an infringer must meet. From the full-text claims table: one row per
-- claim of every patent since 1976.
SELECT file_year AS year,
       count() AS patents,
       round(median(length(splitByWhitespace(claim_text)))) AS median_words,
       round(quantile(0.9)(length(splitByWhitespace(claim_text)))) AS p90_words
FROM uspto_patents_g_claims
WHERE claim_sequence = 0 AND dependent = ''
GROUP BY year
ORDER BY year;
