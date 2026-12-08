-- A phrase combined with a single token, both through the same index. SearchBench Q15.
SELECT count()
FROM searchbench
WHERE matchPhrase(Body, 'failed to place order') AND hasToken(Body, 'charge');
