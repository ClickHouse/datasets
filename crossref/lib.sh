# Crossref metadata: https://api.crossref.org/ and the annual public data file.
#
# Both sources are the same JSON object per work, so both go through the same two extractions below -
# the API path just wraps them in a response envelope, which crossref_fetch.py strips.
CROSSREF_UA="${CROSSREF_UA:-ClickHouse datasets project (+https://github.com/ClickHouse/datasets; mailto:milovidov@clickhouse.com)}"

# Crossref's date-parts are [[year]], [[year, month]] or [[year, month, day]], and a work may have
# none. arrayResize pads the missing components, and makeDate32 clamps a nonsensical one.
CROSSREF_DATE="if(length(dp) = 0 OR arrayResize(dp[1], 3, 0)[1] NOT BETWEEN 1 AND 9999, NULL,
    makeDate32(arrayResize(dp[1], 3, 0)[1], greatest(arrayResize(dp[1], 3, 0)[2], 1), greatest(arrayResize(dp[1], 3, 0)[3], 1)))"

# crossref_load_works <table> <file.jsonl or glob>
crossref_load_works() {
    local t="$1" f="$2"
    ch_insert_local "$t" "
        WITH JSONExtract(line, 'published', 'date-parts', 'Array(Array(Int32))') AS dp
        SELECT
            lower(JSONExtractString(line, 'DOI')) AS doi,
            JSONExtractString(line, 'type') AS type,
            JSONExtract(line, 'title', 'Array(String)')[1] AS title,
            JSONExtract(line, 'subtitle', 'Array(String)')[1] AS subtitle,
            JSONExtract(line, 'container-title', 'Array(String)')[1] AS container_title,
            JSONExtract(line, 'short-container-title', 'Array(String)')[1] AS short_container_title,
            JSONExtractString(line, 'publisher') AS publisher,
            toUInt32OrZero(JSONExtractString(line, 'member')) AS member,
            JSONExtractString(line, 'prefix') AS prefix,
            $CROSSREF_DATE AS published,
            toDateTime(intDiv(JSONExtractInt(line, 'created', 'timestamp'), 1000)) AS created,
            toDateTime(intDiv(JSONExtractInt(line, 'deposited', 'timestamp'), 1000)) AS deposited,
            toDateTime(intDiv(JSONExtractInt(line, 'indexed', 'timestamp'), 1000)) AS indexed,
            JSONExtractString(line, 'volume') AS volume,
            JSONExtractString(line, 'issue') AS issue,
            JSONExtractString(line, 'page') AS page,
            JSONExtractString(line, 'article-number') AS article_number,
            JSONExtract(line, 'ISSN', 'Array(String)') AS issn,
            JSONExtract(line, 'ISBN', 'Array(String)') AS isbn,
            JSONExtractString(line, 'language') AS language,
            JSONExtractString(line, 'URL') AS url,
            JSONExtract(line, 'subject', 'Array(String)') AS subject,
            arrayMap(a -> tuple(a.1, a.2, a.3, replaceRegexpOne(a.4, '^https?://orcid\\\\.org/', ''),
                                arrayFilter(x -> notEmpty(x), arrayMap(x -> x.1, a.5))),
                JSONExtract(line, 'author', 'Array(Tuple(
                    given String, family String, sequence String, ORCID String,
                    affiliation Array(Tuple(name String))))')) AS authors,
            length(authors) AS author_count,
            JSONExtractUInt(line, 'reference-count') AS reference_count,
            JSONExtractUInt(line, 'is-referenced-by-count') AS is_referenced_by_count,
            arrayFilter(x -> notEmpty(x), arrayMap(x -> x.1,
                JSONExtract(line, 'license', 'Array(Tuple(URL String))'))) AS license,
            arrayMap(x -> tuple(x.1, x.2, x.3),
                JSONExtract(line, 'funder',
                    'Array(Tuple(name String, DOI String, award Array(String)))')) AS funders,
            JSONExtractString(line, 'abstract') AS abstract
        FROM file('$f', LineAsString)
        WHERE notEmpty(doi)"
}

# crossref_load_references <table> <file.jsonl or glob>
crossref_load_references() {
    local t="$1" f="$2"
    ch_insert_local "$t" "
        WITH JSONExtract(line, 'reference', 'Array(Tuple(
                DOI String, key String, unstructured String, \`article-title\` String,
                \`journal-title\` String, volume String, \`first-page\` String, year String,
                author String))') AS refs
        SELECT
            lower(JSONExtractString(line, 'DOI')) AS doi,
            n AS sequence,
            lower(r.1) AS ref_doi,
            r.2 AS key,
            r.3 AS unstructured,
            r.4 AS article_title,
            r.5 AS journal_title,
            r.6 AS volume,
            r.7 AS first_page,
            toUInt16OrZero(substring(r.8, 1, 4)) AS year,
            r.9 AS author
        FROM file('$f', LineAsString)
        ARRAY JOIN refs AS r, arrayEnumerate(refs) AS n
        WHERE notEmpty(doi)"
}

# crossref_load <works table> <references table> <file.jsonl or glob>
crossref_load() {
    crossref_load_works "$1" "$3"
    crossref_load_references "$2" "$3"
}
