-- Every page of every newspaper the Library of Congress has digitised and run through OCR:
-- American local news from 1756 to 1963, one row a page.
--
-- From the National Digital Newspaper Program's own bulk tarballs. There is no copyright on
-- these pages and the Library asserts none; see the dataset README.
--
-- `text` is raw OCR of nineteenth-century newsprint. It is not clean, and that is the shape
-- of the dataset rather than a defect: columns run together, long s is read as f, and a
-- damaged page produces damaged words. Searching it works; parsing it does not.
ATTACH TABLE datasets.chronicling_america_pages UUID '30bed15d-e137-5d72-bd7a-f1d8e26d0224'
(
    lccn LowCardinality(String) COMMENT 'Library of Congress control number, which identifies the newspaper: https://www.loc.gov/item/<lccn>/',
    date Date32 COMMENT 'The issue date printed on the paper',
    edition UInt8 COMMENT '1 for most days; a paper that printed twice has 2',
    page UInt16 COMMENT 'Sequence within the issue, counting from 1',
    batch LowCardinality(String) COMMENT 'The digitisation batch the page came in, which is also the tarball name: ak_albatross_ver01',
    text String CODEC(ZSTD(9)) COMMENT 'The OCR, as the scanning contractor produced it',

    -- Full-text search over `text`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (lccn, date, edition, page)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
