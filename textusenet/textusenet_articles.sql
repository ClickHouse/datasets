-- The text Usenet backup: 1,914 hierarchies of discussion groups, through Usenet's long decline.
--
-- A news spool somebody dumped to the Internet Archive in 2022: every article of every TEXT
-- newsgroup they carried, one file per article, tarred up per hierarchy. It is the natural
-- continuation of [usenet](../usenet/), which is the UTZOO tapes and stops in June 1991 - this
-- picks up where those leave off and runs through the decade Usenet was at its largest.
--
--     SELECT toYear(date) AS y, count() FROM datasets.textusenet_articles
--     WHERE newsgroup = 'rec.arts.sf.written' GROUP BY y ORDER BY y
--
-- alt.*, comp.*, news.* AND uk.* ARE NOT HERE. The archive is 30 items named for the first
-- letter of the hierarchy, and the items for a, c, e, g, h, n and u were never uploaded. So the
-- two largest text hierarchies in Usenet's history are both missing, along with news.* and the
-- British groups. What IS here is rec (408 GB on its own), misc, talk, soc and sci from the
-- Big Eight, plus about 1,900 national, regional and ISP hierarchies - de, it, italia, japan,
-- dk, su, telepac, lada - which makes this unusually good for non-English Usenet and unusable
-- as a picture of Usenet as a whole.
--
--     SELECT hierarchy, count() FROM datasets.textusenet_articles GROUP BY hierarchy ORDER BY 2 DESC
--
-- The relay chain was stripped before the backup was made. `route` is the Path header, which
-- in [usenet](../usenet/) is a bang path naming every machine that carried the article and is
-- the best map of the pre-internet network anyone has. Here the spool's server rewrote it to
-- the single token `not-for-mail` on 7,002,664 of dk's 7,002,709 articles. The column is kept
-- because a few dozen articles did keep a full chain, but this dataset cannot answer who
-- carried what. The Message-ID domain is the usable substitute - see queries/05.
--
-- Each hierarchy covers the years its server carried it, and that is not the same span for any
-- two of them. dk runs 2003-02 to 2021-02 with nothing at all before 2003 and 24 undated
-- articles in seven million. Do not assume a hierarchy spans Usenet's whole history: check with
-- queries/01 before reading a trend across hierarchies, because a hierarchy appearing in 2003
-- is a spool that began in 2003, not a group that was founded then.
--
-- The spool is a diablo/INN TREE, so `path` is the article's position in it -
-- `ka/fh/www/.art2` is article 2 of ka.fh.www. The `.db` files beside the articles are binary
-- NOV overview indexes and are not loaded; everything here is parsed from the articles
-- themselves, so no header is taken on the index's word.
--
-- The group comes from the header. The spool path gives it too, and the two agree far more
-- often than they did for the UTZOO tapes, but the header is what the poster wrote and the
-- path is where one server happened to file it. Same rule as usenet: a crossposted article is
-- stored once, so `has(newsgroups, 'x')` is the honest filter and `newsgroup = 'x'` only finds
-- the ones whose author listed it first.
--
-- SO `newsgroup` CAN NAME A HIERARCHY THAT IS NOT IN THIS DATASET, and the difference matters
-- here more than it looks. `hierarchy` is the spool the article was actually loaded from;
-- `newsgroup` is what the poster typed. Loading dk alone produces 7,589 articles whose
-- `newsgroup` starts with `alt.`, across 655 alt group names - every one a dk article
-- crossposted to alt by an author who listed alt first. They are not an alt spool and they are
-- not a sample of one: they are the subset of alt that Danes crossposted into. To count what is
-- really here, group by `hierarchy`.
--
-- A few group names are not legal group names, because the header is kept as written. Trailing
-- semicolons ('dk.livssyn;'), the odd email address, Danish letters in a deliberate
-- `dk.test.utf8-...` group: 50 articles out of dk's 7,002,709. Not repaired, because guessing
-- which group a malformed header meant is an edit to the record.
--
-- On copyright and content. Same position as [usenet](../usenet/): these are posts by
-- individuals, no license was ever granted, and the archive is a long-public historical record.
-- Unlike UTZOO this is recent enough that some authors are alive and findable, and it is a
-- complete spool rather than a curated one - it carries the spam, the flamewars and the adult
-- discussion groups exactly as the server received them. `sexzilla` is a 23 GB hierarchy.
ATTACH TABLE datasets.textusenet_articles UUID '0eaf71a2-49f7-5061-b257-c84d34b095e4'
(
    -- The top-level hierarchy, from the tarball name: 'rec', 'de', 'italia', 'telepac'.
    hierarchy LowCardinality(String),
    -- The first group in the article's `Newsgroups` header. Empty if the header did not survive.
    newsgroup LowCardinality(String),
    newsgroups Array(String),                   -- every group it was posted to
    date DateTime,                              -- UTC; 0 where the Date header will not parse
    `from` String,
    subject String,
    message_id String,
    references Array(String),                   -- the threading
    organization String,
    sender String,
    route String,                               -- the Path: header
    declared_lines Int32,                       -- the Lines: header; -1 if absent
    body String,
    path String,                                -- position in the spool, e.g. 'ka/fh/www/.art2'

    -- Full-text search over `body` and `subject`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(body, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX body_text(body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(body)) GRANULARITY 1,
    INDEX subject_text(subject) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(subject)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
ORDER BY (hierarchy, newsgroup, date, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
