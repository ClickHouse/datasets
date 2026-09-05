-- Reverse names of a /24 (primary key range scan).
SELECT ip, status, domain, ttl FROM rdns WHERE ip BETWEEN toIPv4('1.1.1.0') AND toIPv4('1.1.1.255') ORDER BY ip, time DESC LIMIT 1 BY ip;
