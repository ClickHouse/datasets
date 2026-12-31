-- The hash of an entry as the log's Merkle tree has it, which is what a log is asked for a proof of
-- (get-proof-by-hash), and what its signed root hash can be computed from. An RFC 6962 log is stored as
-- the MerkleTreeLeaf itself. A static log is stored as its tile has it: without the first two bytes,
-- and followed by the precertificate and the hashes of the chain, which do not count. The logs of
-- kind 'static-sth' sign the entry with its extensions (its index in the log) left empty.
WITH substring(leaf_input, 3, 2) = unhex('0000') AS is_rfc6962,
     provider IN (SELECT provider FROM certificate_transparency_logs WHERE kind = 'static-sth') AS is_static_sth,
     if(substring(leaf_input, 10, 1) = unhex('01'), 42, 10) AS start,
     start + 3 + reinterpretAsUInt32(reverse(substring(leaf_input, start + 1, 3))) AS cert_end,
     cert_end + 2 + reinterpretAsUInt16(reverse(substring(leaf_input, cert_end + 1, 2))) AS entry_end
SELECT provider, log_id,
       lower(hex(SHA256(multiIf(
           is_rfc6962, concat(unhex('00'), leaf_input),
           is_static_sth, concat(unhex('000000'), substring(leaf_input, 1, cert_end), unhex('0000')),
           concat(unhex('000000'), substring(leaf_input, 1, entry_end)))))) AS leaf_hash
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 12:01:00'
ORDER BY provider, log_id
LIMIT 1000;
