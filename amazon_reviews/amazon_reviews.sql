-- Amazon customer reviews, 1995-2015: 151 million reviews of products sold on Amazon.com.
ATTACH TABLE datasets.amazon_reviews UUID '4f925527-8fff-53e4-acfc-943cf0f63c57'
(
    review_date Date,
    marketplace LowCardinality(String),
    customer_id UInt64,
    review_id String,
    product_id String,
    product_parent UInt64,
    product_title String,
    product_category LowCardinality(String),
    star_rating UInt8,
    helpful_votes UInt32,
    total_votes UInt32,
    vine Bool,
    verified_purchase Bool,
    review_headline String,
    review_body String,
    PROJECTION helpful_votes
    (
        SELECT *
        ORDER BY helpful_votes
    ),

    -- Full-text search over `review_body` and `product_title` and `review_headline`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(review_body, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX review_body_text(review_body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(review_body)) GRANULARITY 1,
    INDEX product_title_text(product_title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(product_title)) GRANULARITY 1,
    INDEX review_headline_text(review_headline) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(review_headline)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (review_date, product_category)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
