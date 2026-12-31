-- Names that begin like a well-known one but belong to somebody else, such as
-- paypal.com.something.example: certificates of the last hour of a day, a usual sign of phishing.
SELECT arrayJoin(cert_san) AS name, any(extract(cert_issuer, 'O=([^,]+)')) AS issuer, min(timestamp) AS logged
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00'
  AND match(name, '(paypal|apple|google|microsoft|amazon)\\.com[.-]')
GROUP BY name
ORDER BY logged
LIMIT 1000;
