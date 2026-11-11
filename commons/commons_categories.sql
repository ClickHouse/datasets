-- Which categories each page is in: 1.18 billion rows, and the only classification Commons has.
--
-- Commons has no tags and no subject index. Everything findable about a file is findable
-- because somebody put it in a category, and a well-described photograph is in a dozen -
-- the place, the year, the subject, the author, the licence, the maintenance backlog it is
-- waiting in. That is why this table is eight times the size of the file table.
--
-- `category` is the category's page title, underscored and without the `Category:` prefix.
-- The dump stores it as an id into MediaWiki's `linktarget` table; the loader resolves it, so
-- the name is here directly.
--
-- `type` says what kind of page is in the category - `file`, `subcat` or `page` - which is how
-- the category tree is walked: `subcat` rows are the edges.
ATTACH TABLE datasets.commons_categories UUID '6020275e-8d6f-586a-895e-7cfad553ec6d'
(
    category String COMMENT 'Category page title, underscored, no Category: prefix',
    page_id UInt64 COMMENT 'The page that is in it',
    type LowCardinality(String) COMMENT 'file, subcat or page',
    sortkey_prefix String COMMENT 'The sort key the page was added under, where one was given',
    added DateTime('UTC') COMMENT 'When the page entered the category'
)
ENGINE = MergeTree
ORDER BY (category, page_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
