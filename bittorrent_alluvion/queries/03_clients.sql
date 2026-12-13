-- Which BitTorrent clients were in use in late 2003, read from the peer id each client chose:
-- the original Mainline client sent twelve zero bytes and then random ones; Azureus 2.0.x put
-- "Azureus" in the id and later versions -AZnnnn-; Shadow's experimental client an S and its
-- version, as text (S587--) or as raw bytes (S 05 07 06).
SELECT
    multiIf(
        startsWith(peer_id, '000000000000000000000000'), 'Mainline',
        startsWith(peer_id, '0000000000417a7572657573'), 'Azureus 2.0.x',
        startsWith(peer_id, '2d415a'), concat('Azureus ', arrayStringConcat(splitByString('', unhex(substring(peer_id, 7, 8))), '.')),
        match(peer_id, '^53(3[0-9]){3}2d2d'), concat('Shadow ', arrayStringConcat(splitByString('', unhex(substring(peer_id, 3, 6))), '.')),
        match(peer_id, '^530[0-9]0[0-9]0[0-9]'), concat('Shadow ', toString(reinterpretAsUInt8(unhex(substring(peer_id, 3, 2)))), '.',
                                                     toString(reinterpretAsUInt8(unhex(substring(peer_id, 5, 2)))), '.',
                                                     toString(reinterpretAsUInt8(unhex(substring(peer_id, 7, 2))))),
        match(peer_id, '^55(3[0-9]){3}2d2d'), 'UPnP NAT BitTorrent',
        'other') AS client,
    uniqExact(info_hash, peer_id) AS sessions,
    round(100 * sessions / sum(sessions) OVER (), 2) AS percent
FROM bittorrent_alluvion_sessions
GROUP BY client
ORDER BY sessions DESC
LIMIT 1000;
