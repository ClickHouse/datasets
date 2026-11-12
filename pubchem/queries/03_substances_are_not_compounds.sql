-- Who deposits chemistry, and how much of what they deposit is structurally new.
--
-- Every row of pubchem_substances is one organisation's record of one material. Many of them
-- are the same molecule: vendors' catalogues, screening libraries and curated databases all
-- deposit aspirin. `cid` is the structure PubChem matched the record to, and 0 where it could
-- not - a mixture, a polymer, an unparseable drawing.
--
-- The gap between `records` and `structures` is how much of a depositor's collection is
-- duplication, and the `unmatched` column is how much of it is not a single small molecule at
-- all.
SELECT
    source,
    formatReadableQuantity(count()) AS records,
    formatReadableQuantity(uniqExact(cid)) AS structures,
    round(countIf(cid = 0) * 100.0 / count(), 1) AS unmatched_pct
FROM pubchem_substances
GROUP BY source
ORDER BY count() DESC;
