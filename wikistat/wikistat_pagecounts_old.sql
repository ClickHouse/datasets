-- Wikimedia pagecounts, December 2007 to August 2016 - the archive that came before `wikistat`.
--
-- A SEPARATE TABLE ON PURPOSE. It is not an earlier slice of `wikistat`; it is a different
-- instrument pointed at the same thing, and the two disagree by about ninefold.
--
-- `pagecounts-raw` counted every request that reached a squid cache: bots, Special: pages,
-- edit requests, everything. `pageviews` - which `wikistat` holds - applies the Wikimedia
-- pageview definition and filters automated traffic out. Measured on the one hour both
-- datasets cover, 2016-06-01 00:00 UTC:
--
--     English Wikipedia   13,510,378 here      5,171,371 in wikistat    2.6x
--     all projects       164,854,633 here     18,085,369 in wikistat    9.1x
--
-- Appending this to `wikistat` would put that step change in the middle of the series and
-- nothing in a `GROUP BY year` would reveal it. The fifteen months they both cover -
-- 2015-05 to 2016-08 - are deliberately loaded here too, so the ratio can be measured
-- directly for whatever slice of projects and pages you care about rather than taken on
-- trust from the two numbers above.
--
-- `subproject` is the source's own vocabulary and it is NOT the vocabulary `wikistat` uses:
--
--     here           b wikibooks, d wiktionary, m WIKIMEDIA, mw WIKIPEDIA MOBILE,
--                    n wikinews, q wikiquote, s wikisource, v wikiversity, w mediawiki,
--                    wd wikidata, voy wikivoyage
--     in wikistat    m MOBILE WEB, zero Wikipedia Zero, the rest as above
--
-- So `subproject = 'm'` means wikimedia in this table and mobile in `wikistat`, and mobile
-- here is `mw`. Verified: the 2013-06-01 00:00 file has 0 hits for `en.m` and 2,572,192 for
-- `en.mw`; the 2016-06-01 00:00 pageviews file has 4,319,839 for `en.m`.
ATTACH TABLE datasets.wikistat_pagecounts_old UUID 'e57cfc8e-1c22-5617-bcb7-3e1bd625e15f'
(
    time DateTime CODEC(Delta, ZSTD(3)),
    project LowCardinality(String) COMMENT 'Language or site code; no suffix means Wikipedia',
    subproject LowCardinality(String) COMMENT 'The suffix after the dot - see the note above; it is not the vocabulary wikistat uses',
    path String COMMENT 'The page title as requested, URL-decoded. Unfiltered, so some are binary junk the caches logged verbatim' CODEC(ZSTD(3)),
    hits UInt64 COMMENT 'Requests in that hour, counting bots and non-article requests' CODEC(ZSTD(3)),
    bytes UInt64 COMMENT 'Total content bytes returned, which wikistat does not carry' CODEC(ZSTD(3)),
    PROJECTION max_time
    (
        SELECT max(time)
    )
)
ENGINE = MergeTree
ORDER BY (path, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
