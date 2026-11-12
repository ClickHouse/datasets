-- What PubChem is, in six numbers.
--
-- The ratio that matters is substances to compounds: a substance is one depositor saying they
-- had something in a tube, a compound is the normalised structure PubChem derived from it, and
-- the first is roughly twice the second.
SELECT 'compounds' AS what, formatReadableQuantity(count()) AS rows FROM pubchem_compounds
UNION ALL SELECT 'substances', formatReadableQuantity(count()) FROM pubchem_substances
UNION ALL SELECT 'synonyms', formatReadableQuantity(count()) FROM pubchem_synonyms
UNION ALL SELECT 'assays', formatReadableQuantity(count()) FROM pubchem_assays
UNION ALL SELECT 'bioactivity measurements', formatReadableQuantity(count()) FROM pubchem_bioactivity
UNION ALL SELECT 'literature links', formatReadableQuantity(count()) FROM pubchem_references
UNION ALL SELECT 'patent links', formatReadableQuantity(count()) FROM pubchem_patents;
