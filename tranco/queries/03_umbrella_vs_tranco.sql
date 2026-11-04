-- Domains that are big in DNS (Cisco Umbrella) but not among the top websites (Tranco): infrastructure and telemetry.
SELECT u.domain, u.rank AS umbrella_rank, t.rank AS tranco_rank
FROM (SELECT domain, rank FROM cisco_umbrella WHERE date = (SELECT max(date) FROM cisco_umbrella) AND rank BETWEEN 1 AND 1000) AS u
LEFT JOIN (SELECT domain, rank FROM tranco WHERE date = (SELECT max(date) FROM tranco)) AS t USING domain
WHERE t.rank = 0 OR t.rank > 100000 ORDER BY umbrella_rank LIMIT 1000;
