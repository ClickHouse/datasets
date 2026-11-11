-- The eighteen releases, and what each one covers.
--
-- Z.1 - the financial accounts of the United States, once called the flow of funds - is half the
-- dataset on its own: 41,716 series tracking every asset and liability of every sector of the
-- economy back to 1945. H.15 is three hundred series and is the one everybody reads.
--
-- The spans are worth a look. Industrial production and the commercial paper rates start in
-- 1919; H.3 stopped in 2020 and E.2 in 2017; the loan officer survey is dated by the quarter it
-- asks about, which is why its last date is in the future.
SELECT
    release,
    name,
    series,
    formatReadableQuantity(observations) AS obs,
    first,
    last
FROM frb_releases FINAL
ORDER BY observations DESC;
