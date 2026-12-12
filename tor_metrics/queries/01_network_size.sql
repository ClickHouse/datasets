-- How big the Tor network has been, month by month since 2007: relays in an average consensus,
-- how many of them are exits and guards, and the total consensus weight.
--
-- Every hourly consensus is in tor_consensus_entries, so averaging over the month's consensuses
-- gives the typical number of relays a client could choose from at any moment, not the number
-- that ever appeared (which is much larger: relays come and go every day).
--
-- `weight` is the sum of the consensus bandwidth weights, roughly the network's capacity in
-- MB/s as the bandwidth authorities measured it; it is NULL for the early consensuses, which had
-- no "w" lines.
SELECT
    toStartOfMonth(valid_after) AS month,
    uniqExact(valid_after) AS consensuses,
    round(count() / consensuses) AS relays,
    round(countIf(has(flags, 'Exit')) / consensuses) AS exits,
    round(countIf(has(flags, 'Guard')) / consensuses) AS guards,
    round(sum(bandwidth) / consensuses / 1000) AS weight_mb_s
FROM tor_consensus_entries
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'relays, exits, guards';
