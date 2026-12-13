-- TLS certificate issuers.
SELECT certificate_issuer, count() AS sites FROM minicrawl WHERE date = (SELECT max(date) FROM minicrawl) AND certificate_ok GROUP BY certificate_issuer ORDER BY sites DESC LIMIT 1000;
