-- The first named addresses in the space, which is where you meet 1.0.0.1 answering to
-- `one.one.one.one` - Cloudflare's resolver, and the first thing the FOSDEM talk points at when
-- the table is sorted by address.
--
-- Nothing below 1.0.0.0 appears: 0.0.0.0/8 is reserved and was never scanned.
SELECT ip, domain, time
FROM reversedns
WHERE status = 0 AND domain != ''
ORDER BY ip
LIMIT 1000;
