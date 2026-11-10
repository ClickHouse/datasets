-- Where the anonymous edits are.
--
-- `contributor_id` is 0 for an edit made without logging in, and `contributor` is then the
-- IP address. Comparing that rate across namespaces says something about each one: articles
-- take edits from passers-by, the project namespace where policy is written almost never
-- does, and user talk pages are where the IPs turn up to complain.
--
-- This is the LAST revision of each page, not all of them, so it is "who touched it most
-- recently" rather than "who wrote it". For authorship over time, see mediawiki_history.
SELECT p.namespace AS ns,
       any(n.name) AS called,
       count() AS pages,
       countIf(p.contributor_id = 0) AS last_edited_anonymously,
       round(countIf(p.contributor_id = 0) / count(), 3) AS anon_share,
       round(countIf(p.is_minor) / count(), 3) AS minor_share
FROM wikipedia AS p
LEFT JOIN wikipedia_namespaces AS n ON n.wiki = p.wiki AND n.namespace = p.namespace
WHERE p.wiki = 'cowiki'
GROUP BY ns
HAVING pages > 50
ORDER BY anon_share DESC;
