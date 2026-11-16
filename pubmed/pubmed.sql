-- One row per PubMed citation: the whole of MEDLINE and the rest of PubMed with it.
--
-- PubMed is wider than MEDLINE. MEDLINE is the indexed core - the records that carry MeSH
-- headings, assigned by hand - and PubMed also holds ahead-of-print citations, publisher-
-- supplied records that were never indexed, and the out-of-scope articles of indexed journals.
-- `status` says which a row is: MEDLINE for the indexed ones, PubMed-not-MEDLINE for the rest.
-- Everything NCBI distributes is here, not just the indexed subset.
--
-- A ReplacingMergeTree on the PMID, versioned by `date_revised`. NCBI reissues a citation
-- whenever anything about it changes - a correction, a newly assigned MeSH heading, a retraction
-- notice - and the daily update files carry the new version of the whole record rather than a
-- diff. The newest revision of a PMID wins; use FINAL, or GROUP BY pmid with argMax, if you
-- cannot wait for a merge.
--
-- `deleted` marks a citation NCBI has withdrawn. The update files list those PMIDs in a
-- <DeleteCitation> block, and a withdrawal is recorded here as a row rather than as an absence,
-- so that a reader can tell "never existed" from "taken back".
ATTACH TABLE datasets.pubmed UUID '5bb42722-d291-5a6b-9f3d-64cc415ad8ac'
(
    pmid UInt32,
    version UInt16 COMMENT 'The PMID Version attribute; a reissue of the same citation increments it',
    status LowCardinality(String) COMMENT 'MEDLINE, PubMed-not-MEDLINE, In-Process, In-Data-Review, Publisher',
    deleted UInt8 DEFAULT 0 COMMENT '1 if NCBI has withdrawn the citation',

    title String,
    vernacular_title String COMMENT 'The title in the language it was published in, where the article was not published in English. `title` is then NLM''s English translation, in square brackets - 4.8 M of 41.4 M citations - and for a few tens of thousands of records NLM supplies no translation at all and `title` is empty, so this is the only title there is.',
    abstract String COMMENT 'Sections of a structured abstract are joined with a blank line, each under its own label',
    coi_statement String COMMENT 'The conflict-of-interest declaration, where the publisher supplied one',

    journal LowCardinality(String),
    journal_abbrev LowCardinality(String) COMMENT 'The ISO abbreviation, which is what citations use',
    nlm_id LowCardinality(String) COMMENT 'NLM''s own identifier for the journal',
    issn LowCardinality(String),
    country LowCardinality(String) COMMENT 'Where the journal is published, not where the work was done',
    volume String,
    issue String,
    pages String,

    -- PubDate is not always a date. A journal may be dated `1975 Jun`, `Winter 1998` or
    -- `1975-1976`, and NCBI keeps that as written in a MedlineDate element. `pub_date` is the
    -- best Date32 that can be made of it - the first day of the earliest month it names - and
    -- `pub_date_raw` is what the record actually said, so nothing is lost to the coercion.
    pub_date Date32,
    pub_date_raw String,
    article_date Date32 COMMENT 'Electronic publication date, where the publisher gave one',
    date_completed Date32 COMMENT 'When NLM finished indexing it',
    date_revised Date32 COMMENT 'When the record last changed - the version column of this table',
    entrez_date Date32 COMMENT 'When it first entered PubMed',

    languages Array(LowCardinality(String)),
    publication_types Array(LowCardinality(String)) COMMENT 'Journal Article, Review, Randomized Controlled Trial, Retracted Publication ...',
    publication_status LowCardinality(String),

    doi String,
    pmc String COMMENT 'The PubMed Central id, where the full text is open',
    pii String,

    authors Nested(
        last_name String,
        fore_name String,
        initials String,
        orcid String,
        affiliation String) COMMENT 'In the order the article lists them; a group author appears with its collective name in last_name',

    mesh Nested(
        ui String,
        term String,
        major UInt8,
        qualifiers Array(String)) COMMENT 'The assigned MeSH headings. Empty for anything not MEDLINE-indexed',

    chemicals Nested(
        registry String,
        name String) COMMENT 'Substances named in the article, by CAS registry number',

    grants Nested(
        id String,
        agency String,
        country String),

    keywords Array(String) COMMENT 'The author''s own keywords, which MeSH headings are not',

    loaded_at DateTime DEFAULT now(),

    -- Full-text search over `abstract`, `title` and `vernacular_title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(abstract, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX abstract_text(abstract) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(abstract)) GRANULARITY 1,
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1,
    INDEX vernacular_title_text(vernacular_title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(vernacular_title)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(date_revised)
ORDER BY pmid
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
