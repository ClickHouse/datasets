-- Which TLD the reverse names sit under. `net` beating `com` is the signature of reverse DNS
-- rather than of the web: these are names an access provider generates for its own customers,
-- and the big consumer ISPs (comcast.net, bbtec.net, sbcglobal.net) are all under `net`.
SELECT topLevelDomain(domain) AS tld, count() AS addresses
FROM reversedns
WHERE status = 0 AND domain != ''
GROUP BY tld
ORDER BY addresses DESC
LIMIT 1000;
