-- Certificates for IP addresses rather than names. cert_san has DNS names only and is empty for them, so
-- the address is read from the certificate itself: the subject alternative name extension
-- (OID 2.5.29.17, marked critical when the subject is empty) with an entry of type iPAddress, 0x87.
WITH position(leaf_input, unhex('0603551D11')) AS oid,
     if(substring(leaf_input, oid + 5, 1) = unhex('01'), 12, 9) + oid AS san
SELECT IPv4NumToString(reinterpretAsUInt32(reverse(substring(leaf_input, san + 2, 4)))) AS ip,
       any(extract(cert_issuer, 'O=([^,]+)')) AS issuer,
       uniq(cert_issuer, cert_serial) AS certificates,
       any(dateDiff('day', cert_not_before, cert_not_after + 1)) AS days,
       min(timestamp) AS logged
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00'
  AND empty(cert_san) AND oid > 0 AND substring(leaf_input, san, 2) = unhex('8704')
GROUP BY ip
ORDER BY certificates DESC, ip
LIMIT 1000;
