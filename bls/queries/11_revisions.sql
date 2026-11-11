-- What BLS has flagged, and what the flags mean.
--
-- `footnotes` is usually empty and occasionally carries one or more letters that resolve in
-- bls_codes under dimension 'footnote'. They are the survey telling you something about the
-- number: that it is preliminary, that it was revised, that the series changed definition, that
-- the cell was too small to publish. Each survey defines its own letters, so the join needs the
-- survey as well as the code - 'R' is not the same thing in two of them.
--
-- And on `upper()`, because the case does not always match. Two of the injury surveys write
-- 'c' and 'z' in the data where their own mapping file has 'C' and 'Z'; joining as published
-- leaves 1,677,636 observations carrying a footnote nobody can read.
SELECT
    o.survey,
    o.footnotes AS code,
    any(c.name) AS means,
    formatReadableQuantity(count()) AS observations
FROM bls_observations AS o
LEFT JOIN bls_codes AS c
    ON c.survey = o.survey AND c.dimension = 'footnote' AND upper(c.code) = upper(o.footnotes)
WHERE o.footnotes != ''
GROUP BY o.survey, o.footnotes
ORDER BY count() DESC
LIMIT 25;
