-- CAA records name the certificate authorities a domain allows. The share of names that restrict
-- issuance at all, and which authorities they name: Let's Encrypt, then the commercial CAs.
SELECT lower(trim(BOTH '"' FROM splitByChar(' ', rec)[3])) AS authority,
       count() AS records,
       round(100 * records / sum(records) OVER (), 2) AS pct
FROM merklemap_dns
ARRAY JOIN values AS rec
WHERE type = 'CAA' AND error = '' AND splitByChar(' ', rec)[2] = 'issue'
GROUP BY authority
ORDER BY records DESC
LIMIT 1000;
