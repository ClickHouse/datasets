-- Around a billion posts from eleven 4chan boards, 2013 to 2026, as the 4plebs archive holds
-- them - including the ones moderators deleted.
--
-- 4plebs runs FoolFuuka with the Asagi scraper, which is the standard stack for 4chan
-- archives, and publishes its whole text database once a year or so. 4chan itself keeps
-- nothing: a thread falls off the board within hours and is gone. Everything here exists
-- because a scraper was watching at the time, which is what makes an imageboard archive a
-- primary source rather than a copy.
--
-- **This is uncurated content from 4chan and some of these boards are the worst of it.**
-- `/pol/` is three quarters of the rows and is the same board as
-- [`fourchan_pol`](../fourchan_pol/) - racism, antisemitism, misogyny and calls for violence,
-- in volume. There are no toxicity scores here; `fourchan_pol` has them for /pol/ between 2016
-- and 2019 and is the table to use if you want to filter rather than read.
--
-- `deleted` is the column that makes this archive worth having. A post removed by a moderator
-- stays here with the flag set - 12.4 million posts, 0.96% of /pol/ and 2.2% of /sp/ - so this
-- is one of the few places the *removed* content of a large platform can be studied at all.
-- They are longer than the posts that survived, not shorter, on nine of the eleven boards.
--
-- `time` is UTC, and getting there took work. Asagi stores the **America/New_York wall clock**
-- as if it were a Unix timestamp, following daylight saving, so the raw column is four or five
-- hours ahead of the instant it describes. The loader reinterprets it; see extract/posts.sql
-- for the two proofs. Anyone reading the dump directly will be out by that much.
--
-- Nobody is named. `name` is Anonymous on almost everything, `poster_hash` is 4chan's
-- per-thread identifier and means nothing across threads, `trip` is a self-chosen tripcode,
-- and `poster_country` is the flag 4chan derived from an IP. **The dump does not contain the
-- IP addresses or the delete passwords** that the Asagi schema has columns for: 4plebs strips
-- `poster_ip` and `delpass` before publishing, and the five columns it holds back are the
-- reason this can be republished at all.
ATTACH TABLE datasets.fourplebs_posts UUID 'db47232e-ba02-513b-8a82-0d25c82cb00c'
(
    board LowCardinality(String) COMMENT 'pol, tv, tg, sp, x, adv, o, s4s, trv, hr, f',
    thread_num UInt64 COMMENT 'The post number of the thread this is in',
    num UInt64 COMMENT 'The post number, unique within a board',
    subnum UInt32 COMMENT 'Non-zero only for ghost posts, which exist in the archive and never did on 4chan',
    op Bool COMMENT 'This is the post that opened the thread',
    time DateTime('UTC'),
    time_expired Nullable(DateTime('UTC')) COMMENT 'When the thread fell off the board; NULL while it was still up',
    title String COMMENT 'The subject line, opening posts mostly',
    comment String COMMENT 'The post body, with 4chan >greentext and >>12345 reply markup as plain text',
    name String COMMENT 'Anonymous on almost everything',
    trip String COMMENT 'A self-chosen tripcode - the only identifier here that persists across threads',
    email String COMMENT 'The options field, which on 4chan is where sage goes rather than an address',
    capcode LowCardinality(String) COMMENT 'N for an ordinary post, M for a moderator, A for an administrator',
    poster_hash String COMMENT 'The per-thread poster id. Identifies one person within one thread and nothing across threads',
    poster_country LowCardinality(String) COMMENT 'The flag 4chan showed, derived from an IP that is not in this dump',
    deleted Bool COMMENT 'Removed by a moderator, and kept here anyway',
    sticky Bool,
    locked Bool,
    spoiler Bool,
    media_filename String COMMENT 'The name the file had on the poster device',
    media_orig String COMMENT 'The name 4chan gave it, which is a timestamp',
    media_hash String COMMENT 'Base-64 MD5 of the attachment. Equal hashes are the same bytes, which is how a reposted image is tracked',
    media_size UInt32,
    media_w UInt16,
    media_h UInt16,
    preview_orig String COMMENT 'The thumbnail file name',
    preview_w UInt16,
    preview_h UInt16,

    -- Full-text search over `comment`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(comment, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX comment_text(comment) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(comment)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (board, thread_num, num)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
