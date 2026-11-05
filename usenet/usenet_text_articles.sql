-- Usenet 2003-2021: a working news server's text spool, about a billion articles.
--
-- The Internet Archive's `textusenet-backup_*` items - 1,914 gzipped tarballs, 0.98 TB, one
-- per top-level hierarchy, uploaded in 2022 by the operator of a news server. Each tarball is
-- that server's spool directory: `rec/arts/movies/.art4268`, one RFC-822 article per file.
-- Where `usenet_articles` is the first decade off Henry Spencer's tapes, this is what Usenet
-- became - and the two do not overlap, so between them they cover 1982-1991 and 2003-2021.
--
--     -- What people posted from, over twenty years of newsreaders.
--     SELECT toYear(date) AS y, extract(user_agent, '^[A-Za-z-]+') AS client, count()
--     FROM datasets.usenet_text_articles WHERE date > '2003-01-01' AND user_agent != ''
--     GROUP BY y, client ORDER BY y, count() DESC
--
-- TEXT, NOT BINARIES. The companion `usenet-*` items on the Internet Archive are the binary
-- groups and run to terabytes of encoded attachments - `alt.sex` alone is 1.77 TB. These are
-- the discussion groups. There is still plenty of spam in them; it is a news spool, not a
-- curated corpus.
--
-- WHAT IS AND IS NOT HERE. The hierarchies are whatever that server carried, and the big
-- English-language ones are only partly among them: `rec` (408 GB on its own), `misc`,
-- `talk`, `soc` and `sci` are here; `comp`, `news`, `alt` and `humanities` are not - those
-- items were never uploaded. Much of the rest is national and provider hierarchies: `de`,
-- `it`, `italia`, `japan`, `dk`, `telepac` (Portugal Telecom), `lada`, `viwa`, `quicknet`.
--
-- AN ARTICLE APPEARS ONCE, filed under one group, even when it was posted to several. 14% of
-- articles name a different group first in their own `Newsgroups` header than the directory
-- they were filed in. So the group to filter on depends on the question:
--
--     WHERE spool_group = 'rec.arts.movies'      -- the copy this server filed there: indexed,
--                                                -- prunes, and counts each article once
--     WHERE has(newsgroups, 'rec.arts.movies')   -- every article posted to the group, including
--                                                -- those filed under a crossposted group
--
-- ON COPYRIGHT, the position is the same as for `usenet_articles` and no better: these are
-- posts written by individuals, no licence was ever granted for them, and the archive is
-- treated as the public historical record it has been for twenty years. It is not offered
-- under any licence this collection can grant.
ATTACH TABLE datasets.usenet_text_articles UUID 'efe22c1e-df92-4671-b26b-293b022d0b85'
(
    -- The first group named in the article's own `Newsgroups` header. NOT necessarily the
    -- group this copy was filed under, and not the only group it went to - see above.
    newsgroup LowCardinality(String),
    -- Every group from the `Newsgroups` header, in the order the poster wrote them.
    newsgroups Array(String),
    date DateTime,                              -- from the Date header, UTC; 0 if unparseable
    `from` String,                              -- 'ramon@sixpencesoftware.com (Ramon Teddi)'
    subject String,
    message_id String,                          -- '<jBZZsooV3SeL3C7jh1oUUS@k3.test-team>'
    references Array(String),                   -- the References header: the threading
    organization String,
    sender String,
    -- Which newsreader posted it, from User-Agent, X-Newsreader, X-Mailer or X-HTTP-UserAgent,
    -- whichever came first: 'Mozilla/5.0', 'tin/1.8.3', 'Forte Agent 3.3/32.846'. Empty on the
    -- articles that carried none - most spam, and most of what web gateways posted.
    user_agent String,
    content_type String,                        -- 'text/plain; charset=ISO-8859-1'
    route String,                               -- the Path: header, the hop list back to the origin
    declared_lines Int32,                       -- the Lines: header as written; -1 if absent
    body String,
    -- The top-level hierarchy, which is also the tarball this came out of: 'rec', 'de', 'it'.
    hierarchy LowCardinality(String),
    -- The group whose spool directory held this copy, read from the path: 'rec/arts/movies' is
    -- 'rec.arts.movies'. This is the sort key, so it is the one that prunes.
    spool_group LowCardinality(String),
    path String                                 -- the file's path inside the tarball
)
ENGINE = MergeTree
-- No PARTITION BY, for the reason given in usenet_articles.sql.
-- By spool_group rather than by newsgroup, which is the difference between this table and that
-- one. The load appends a hierarchy at a time in the spool's own directory order, so a key
-- starting at spool_group means each tarball lands as one contiguous range that overlaps
-- nothing already written; keying on the header's first group would scatter every append
-- across the whole table, since 14% of articles name some other hierarchy first.
ORDER BY (spool_group, date, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
