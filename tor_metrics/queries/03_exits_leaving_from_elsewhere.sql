-- Exit relays whose traffic leaves the network from a different address than the one they
-- advertise.
--
-- A relay's consensus entry gives the IPv4 address of its OR port; TorDNSEL makes a connection
-- through the relay and records the address the connection actually arrives from. For most exits
-- the two are the same. Where they differ, the relay sits behind NAT or a separate outbound
-- address, and a block list built from the consensus alone would miss its traffic - which is why
-- services use the exit lists rather than the consensus to recognise Tor.
--
-- One month, each relay once, with every address it was seen leaving from.
WITH advertised AS
(
    SELECT fingerprint, groupUniqArray(address) AS or_addresses, any(nickname) AS nickname
    FROM tor_consensus_entries
    WHERE valid_after >= '2026-10-01' AND valid_after < '2026-11-01' AND has(flags, 'Exit')
    GROUP BY fingerprint
)
SELECT
    fingerprint,
    a.nickname,
    a.or_addresses,
    groupUniqArray(exit_address) AS seen_leaving_from
FROM tor_exit_lists AS e
INNER JOIN advertised AS a USING (fingerprint)
WHERE list_time >= '2026-10-01' AND list_time < '2026-11-01'
GROUP BY fingerprint, a.nickname, a.or_addresses
HAVING NOT hasAll(a.or_addresses, seen_leaving_from)
ORDER BY length(seen_leaving_from) DESC, fingerprint
LIMIT 1000;
