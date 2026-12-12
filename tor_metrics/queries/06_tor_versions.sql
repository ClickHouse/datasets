-- How fast relays upgrade: the share of relays on each Tor release series, month by month,
-- from the version line of every consensus entry ("v Tor 0.4.9.15").
--
-- A release series is the first three components (0.4.9). Old series linger for years on
-- unattended machines; the authorities periodically stop listing relays below a minimum version,
-- which shows up as an old series dropping to zero in one month.
SELECT month, series, relays, share
FROM
(
    SELECT
        toStartOfMonth(valid_after) AS month,
        extract(version, '^Tor ([0-9]+\\.[0-9]+\\.[0-9]+)') AS series,
        round(count() / uniqExact(valid_after)) AS relays,
        round(relays / sum(relays) OVER (PARTITION BY month), 3) AS share
    FROM tor_consensus_entries
    WHERE valid_after >= '2015-01-01'
    GROUP BY month, series
)
WHERE share >= 0.01
ORDER BY month, series
FORMAT Chart
SETTINGS chart_y = 'share';
