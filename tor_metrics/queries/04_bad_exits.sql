-- Relays the directory authorities flagged BadExit: exits caught tampering with traffic (SSL
-- stripping, injecting content, rewriting Bitcoin addresses) or otherwise misbehaving. Clients
-- keep using them as middle relays but never exit through them.
--
-- When each one was first and last flagged, for how many hourly consensuses, and what platform it
-- claimed in the descriptor the consensus pointed to.
SELECT
    e.fingerprint,
    any(e.nickname) AS nickname,
    min(e.valid_after) AS first_flagged,
    max(e.valid_after) AS last_flagged,
    count() AS hours_flagged,
    groupUniqArray(3)(toString(e.address)) AS addresses,
    any(d.platform) AS platform
FROM tor_consensus_entries AS e
LEFT JOIN
(
    SELECT descriptor_digest, platform FROM tor_server_descriptors
    WHERE descriptor_digest IN (SELECT descriptor_digest FROM tor_consensus_entries WHERE has(flags, 'BadExit'))
) AS d ON d.descriptor_digest = e.descriptor_digest
WHERE has(e.flags, 'BadExit')
GROUP BY e.fingerprint
ORDER BY hours_flagged DESC
LIMIT 1000;
