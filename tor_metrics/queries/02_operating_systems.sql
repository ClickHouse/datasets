-- Which operating systems Tor relays run on, year by year, from what each relay says about
-- itself in its server descriptors ("platform Tor 0.4.9.11 on Linux").
--
-- Counted as distinct relays (fingerprints) per year rather than descriptors, because a relay
-- republishes every 18 hours and a long-lived relay would otherwise count thousands of times.
-- Linux has dominated throughout; Windows was a large share of the early volunteer network and
-- the BSDs a steady few per cent.
SELECT
    toYear(published) AS year,
    multiIf(os ILIKE 'Linux%', 'Linux',
            os ILIKE 'Windows%', 'Windows',
            os ILIKE '%BSD%' OR os ILIKE 'DragonFly%', 'BSD',
            os ILIKE 'Darwin%', 'macOS',
            os = '', '(not stated)',
            'other') AS family,
    uniqExact(fingerprint) AS relays,
    round(relays / sum(relays) OVER (PARTITION BY year), 3) AS share
FROM tor_server_descriptors
GROUP BY year, family
ORDER BY year, relays DESC
FORMAT Chart
SETTINGS chart_y = 'share';
