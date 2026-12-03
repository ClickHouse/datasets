-- The UTZOO Usenet archive: the first decade of Usenet, 1982-1991.
--
-- 2,084,976 articles from 141 magnetic tapes kept by Henry Spencer at the University of
-- Toronto's Department of Zoology, which quietly archived the whole of Usenet while it was
-- small enough for one site to hold. Nobody else did. When the tapes were finally read in the
-- 2000s they turned out to be the only surviving record of the net's first ten years, and they
-- are where Google Groups' early history came from.
--
--     -- The rise of the personal computer groups, year by year.
--     SELECT toYear(date) AS y, newsgroup, count() FROM datasets.usenet_articles
--     WHERE newsgroup IN ('comp.sys.amiga', 'comp.sys.mac', 'comp.sys.ibm.pc')
--     GROUP BY y, newsgroup ORDER BY y, newsgroup
--
-- A fifth of articles are crossposted, and the archive stores them once. 21% carry more than
-- one group in their `Newsgroups` header, but each is filed under a single directory and
-- appears here once - unlike the Enron corpus, counting rows does not double anything. The
-- consequence is the other way round: `newsgroup` is the ONE group the tape filed it under,
-- and filtering on it will miss crossposted articles that a reader would consider part of the
-- group. `newsgroups` holds the full header, so the honest filter is
--
--     WHERE has(newsgroups, 'comp.lang.c')     -- not  newsgroup = 'comp.lang.c'
--
-- THE `route` COLUMN IS THE UUCP BANG PATH, and it is the thing this archive has that no modern
-- corpus does: `utzoo!utgpu!jarvis.csri.toronto.edu!rutgers!mailrus!ames!ncar!tank!shamash!...`
-- is the actual store-and-forward hop list a message took across the pre-internet network, read
-- right to left. It is a map of how machines were connected in 1989.
--
-- About 2.7% of articles have no usable date or message-ID. These are 1980s messages written by
-- dozens of incompatible news implementations, recovered from decaying tapes; some headers are
-- truncated or corrupt. An article whose Date cannot be parsed is loaded with a zero date
-- rather than dropped, because the article is still the archive's content - but a time series
-- must exclude them, which is what `date > '1979-01-01'` is for.
--
-- ON COPYRIGHT. These are posts written by individuals between 1982 and 1991, and no license
-- was ever granted for them; Usenet predates the idea. The archive has nonetheless been public
-- for about twenty-five years - the University of Toronto released the tapes, Google hosted
-- them from 2001, and the Internet Archive hosts them now - and it is treated here as the
-- established public historical record that it is. It is not offered under any license this
-- collection can grant.
ATTACH TABLE datasets.usenet_articles UUID 'eb0a2c14-5281-57b4-b632-b546c9ac0f54'
(
    -- The first group in the article's own `Newsgroups` header: the one the author posted to
    -- first. NOT the only group it was posted to - see above - and empty for the 0.5% of
    -- articles whose header did not survive the tape.
    --
    -- Taken from the header rather than from the directory the tape filed it in, because the
    -- archive's layout is inconsistent: some tapes put the group straight under the tape and
    -- others interpose a volume directory, and reading the path as a group name invents
    -- newsgroups like `b1.advising` where the group is `advising`.
    newsgroup LowCardinality(String),
    -- Every group from the `Newsgroups` header, in order. Usually one, 21% of the time more.
    newsgroups Array(String),
    date DateTime,                              -- from the Date header, UTC; 0 if unparseable
    `from` String,                              -- 'philo@pnet51.cts.com (Scott Burke)'
    subject String,
    message_id String,                          -- '<860@orbit.UUCP>'; empty on corrupt headers
    -- The articles this one replies to, from the References header. The threading.
    references Array(String),
    organization String,
    sender String,
    route String,                               -- the UUCP Path: header. See above.
    declared_lines Int32,                       -- the Lines: header as written; -1 if absent
    body String,
    -- Which of the 141 tapes this came off: 'b127', or 'Scavenged/B52.scav' for the material
    -- recovered from damaged tapes.
    tape LowCardinality(String),
    path String,                                -- the file's path inside the archive

    -- Full-text search over `body`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(body, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX body_text(body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(body)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- By group then date, because "what did this newsgroup look like over time" is what the archive
-- is for; path completes the key for the articles with no usable date.
ORDER BY (newsgroup, date, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
