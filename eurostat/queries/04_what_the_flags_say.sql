-- The flags, what they resolve to, and why a row with no value can still be worth storing.
--
-- `flags` is a code, and it resolves in eurostat_codes under dimension 'obs_flag' - which has
-- 93 entries, because the codes compose: 'bdep' is "break in time series, definition differs
-- (see metadata), estimated, provisional".
--
-- The ones beginning '@' are different: they come from the confidentiality code list rather than
-- the observation flags, and they are a value's absence rather than a caveat on it. '@C' is
-- confidential and '@N' is not for publication - 220 million rows between them, every one with
-- no value, and they are kept because "withheld" is a statement about the world and not a gap
-- in the file. Rows with neither a value nor a flag are not here at all.
--
-- 'b' is the flag to care about if you compute anything across time: it says the series on
-- either side of that point is not the same series, so a growth rate through it is meaningless.
SELECT
    o.flags,
    coalesce(nullIf(any(f.label), ''), nullIf(any(cf.label), ''), '') AS means,
    formatReadableQuantity(count()) AS observations,
    round(countIf(o.value IS NULL) * 100.0 / count(), 1) AS pct_without_a_value,
    uniqExact(o.dataset) AS datasets
FROM eurostat_observations AS o
LEFT JOIN eurostat_codes AS f
    ON f.dimension = 'obs_flag' AND f.code = o.flags
LEFT JOIN eurostat_codes AS cf
    ON cf.dimension = 'conf_status' AND cf.code = substring(o.flags, 2)
WHERE o.flags != ''
GROUP BY o.flags
ORDER BY count() DESC
LIMIT 1000;
