-- TLS certificate issuers.
SELECT certificate_issuer, count() AS sites FROM minicrawl_processed WHERE date = (SELECT max(date) FROM minicrawl_processed) AND certificate_ok GROUP BY certificate_issuer ORDER BY sites DESC LIMIT 15;
