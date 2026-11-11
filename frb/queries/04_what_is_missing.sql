-- Where the holes are, and what they would have done to your averages.
--
-- The Board writes a sentinel into the value column where it has no figure. It is -9999 in most
-- releases and -999999 in H.4.1, and nothing in the number marks it as special: as a percentage
-- per year, -9999 is not an outlier an eye catches in a mean of a thousand days.
--
-- This dataset has them as NULL and the reason in `status`. The query shows what is in each
-- bucket, and - the point - what the federal funds rate would average if they had been kept.
SELECT
    o.status,
    any(c.description) AS means,
    formatReadableQuantity(count()) AS observations,
    countIf(o.value IS NOT NULL) AS with_a_value
FROM frb_observations AS o
LEFT JOIN frb_codes AS c
    ON c.release = o.release AND c.codelist = 'CL_OBS_STATUS' AND c.code = o.status
GROUP BY o.status
ORDER BY count() DESC;
