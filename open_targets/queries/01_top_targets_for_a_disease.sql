-- The targets most strongly associated with Alzheimer's disease (MONDO_0004975) in Open Targets'
-- overall indirect association scores, with their symbols.
SELECT
    t.approvedSymbol AS target,
    round(a.associationScore, 3) AS score,
    a.evidenceCount AS evidence
FROM datasets.ot_association_overall_indirect AS a
INNER JOIN datasets.ot_target AS t ON t.id = a.targetId
WHERE a.diseaseId = 'MONDO_0004975'
ORDER BY a.associationScore DESC
LIMIT 1000;
