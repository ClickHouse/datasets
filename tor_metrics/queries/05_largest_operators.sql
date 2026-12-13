-- Who runs the Tor network: the operators with the largest share of consensus weight in the most
-- recent consensus, grouped by the contact line in their relays' server descriptors.
--
-- The consensus says which descriptor each relay is running; the descriptor carries the
-- operator's contact (free text, often obfuscated, and sometimes empty). Many large operators run
-- dozens of relays under one contact. `weight_share` is the share of all consensus weight - the
-- probability, roughly, that a client picks one of their relays for a given position.
WITH latest AS
(
    SELECT * FROM tor_consensus_entries
    WHERE valid_after = (SELECT max(valid_after) FROM tor_consensuses)
)
SELECT
    if(d.contact = '', '(no contact)', d.contact) AS operator,
    count() AS relays,
    countIf(has(l.flags, 'Exit')) AS exits,
    sum(l.bandwidth) AS weight,
    round(weight / (SELECT sum(bandwidth) FROM latest), 4) AS weight_share
FROM latest AS l
LEFT JOIN
(
    SELECT descriptor_digest, contact FROM tor_server_descriptors
    WHERE descriptor_digest IN (SELECT descriptor_digest FROM latest)
) AS d ON d.descriptor_digest = l.descriptor_digest
GROUP BY operator
ORDER BY weight DESC
LIMIT 1000;
