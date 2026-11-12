-- What the hundred and twenty million known structures actually look like.
--
-- Mass against element count, which is the crudest useful map of chemical space. The spike
-- below 500 daltons is Lipinski's rule of five doing its work on what people bother to
-- synthesise and register; the long tail above it is peptides, natural products and polymers.
--
-- `formula` is in Hill order, so a leading 'C' means organic and the count of distinct
-- elements comes out of the string without a parser.
SELECT
    intDiv(toUInt32(monoisotopic_mass), 100) * 100 AS mass_bucket,
    formatReadableQuantity(count()) AS compounds,
    round(countIf(startsWith(formula, 'C')) * 100.0 / count(), 1) AS organic_pct,
    round(avg(length(extractAll(formula, '[A-Z][a-z]?'))), 1) AS mean_distinct_elements
FROM pubchem_compounds
WHERE monoisotopic_mass BETWEEN 1 AND 2000
GROUP BY mass_bucket
ORDER BY mass_bucket;
