-- How each record type was answered. HTTPS, SVCB, NAPTR, PTR and TLSA are mostly not there, and many
-- resolvers report that as a server failure rather than an empty answer.
SELECT type,
       count() AS queries,
       round(100 * countIf(error = '') / queries, 1) AS answered_pct,
       round(100 * countIf(error = 'Server Failure') / queries, 1) AS servfail_pct,
       round(100 * countIf(error = 'Non-Existent Domain') / queries, 1) AS nxdomain_pct,
       round(100 * countIf(notEmpty(cname)) / queries, 1) AS via_cname_pct
FROM merklemap_dns
GROUP BY type
ORDER BY queries DESC;
