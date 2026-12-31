-- One certificate and every log it was put into. The certificate is the one most copied in a minute.
WITH (
    SELECT (cert_issuer, cert_serial) FROM certificate_transparency
    WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 12:01:00'
    GROUP BY cert_issuer, cert_serial ORDER BY count() DESC, cert_serial LIMIT 1) AS c
SELECT timestamp, is_precert, provider, log_id, cert_subject, cert_san
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00' AND cert_issuer = c.1 AND cert_serial = c.2
ORDER BY timestamp
LIMIT 1000;
