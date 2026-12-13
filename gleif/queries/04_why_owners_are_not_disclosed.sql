-- Where entities decline to name their ultimate parent. Every LEI holder must report its
-- ultimate accounting parent or file an exception saying why not; most exceptions are benign -
-- the entity is owned by people (NATURAL_PERSONS) or by a parent that does not consolidate it
-- (NON_CONSOLIDATING). The rest are refusals: the parent's consent was not obtained, disclosure
-- is said to be against the law, or harmful to the entity.
--
-- Hong Kong, Guernsey and Delaware have the highest share of refusals among the large
-- jurisdictions (8.6%, 7.2% and 6.8% of currently registered entities on 2026-11-28).
SELECT
    l.legal_jurisdiction AS jurisdiction,
    count() AS entities,
    round(countIf(has(e.reasons, 'NATURAL_PERSONS')) / entities, 2) AS owned_by_people,
    round(countIf(has(e.reasons, 'NON_CONSOLIDATING')) / entities, 2) AS non_consolidating,
    round(countIf(hasAny(e.reasons, ['NON_PUBLIC', 'LEGAL_OBSTACLES', 'CONSENT_NOT_OBTAINED',
        'BINDING_LEGAL_COMMITMENTS', 'DETRIMENT_NOT_EXCLUDED', 'DISCLOSURE_DETRIMENTAL'])) / entities, 3) AS withheld
FROM gleif_reporting_exceptions AS e
JOIN gleif_lei AS l USING (lei)
WHERE e.category = 'ULTIMATE_ACCOUNTING_CONSOLIDATION_PARENT'
  AND l.registration_status = 'ISSUED'
GROUP BY jurisdiction
HAVING entities > 3000
ORDER BY withheld DESC
LIMIT 1000;
