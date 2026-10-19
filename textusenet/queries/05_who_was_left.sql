-- Where the posts came from, by the domain in the Message-ID.
--
-- THE Path HEADER CANNOT ANSWER THIS, which is the first thing to know about this dataset: the
-- server that wrote the spool stripped Path down to `not-for-mail` on 7,002,664 of dk's
-- 7,002,709 articles, so the relay chains that make [usenet](../usenet/) a map of the UUCP
-- network are gone here. The Message-ID domain is what is left - the host that assigned the id
-- is the server the author posted through.
--
-- It shows Usenet's ending. The Danish ISP news servers that carried dk.* in 2004 shut down one
-- by one, and the share posted through Google Groups rises from nothing to a quarter of all
-- traffic by 2020 - not because Google grew, but because everything else went away.
SELECT toYear(date) AS year,
       count() AS articles,
       round(100.0 * countIf(domain ILIKE '%googlegroups.com') / count(), 1) AS pct_google_groups,
       topK(3)(domain) AS top_servers
FROM (
    SELECT date, replaceRegexpOne(message_id, '^.*@([^>]+)>?$', '\1') AS domain
    FROM textusenet_articles
    WHERE date > '1980-01-01' AND message_id != ''
)
GROUP BY year
ORDER BY year;
