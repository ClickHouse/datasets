-- NCBI's taxonomy: one row per taxon, with its rank, its parent, and its lineage already flattened
-- into the ranks people actually ask for.
--
-- This is what makes the rest of the collection answerable. The assembly tables carry a taxid and
-- nothing else, so "how many complete bacterial genomes" or "every assembly of a mammal" is a join
-- to this table and a filter on `superkingdom` or `class`.
--
-- The lineage columns come from NCBI's own rankedlineage.dmp and are empty where the chain has no
-- taxon at that rank - a huge share of the tree is unclassified at one level or another, and that
-- is the data rather than a loading fault. `parent_taxid` and `rank` come from nodes.dmp, so the
-- true tree is still walkable for anything the eight ranks do not cover.
--
-- NCBI's taxonomy is a working index for sequence records, not a nomenclatural authority; it says
-- so itself. Names change and taxids are merged, which is why `retrieved_at` is the version.
ATTACH TABLE datasets.ncbi_taxonomy UUID '6d822a56-c6fa-5f0e-bf81-b9ccd03e87e4'
(
    taxid UInt32,
    name String,                        -- the scientific name
    rank LowCardinality(String),        -- species, genus, no rank, clade...
    parent_taxid UInt32,
    species String,
    genus String,
    family String,
    `order` String,
    class String,
    phylum String,
    kingdom String,
    -- NCBI's own name for this field in rankedlineage.dmp, kept so it is findable, but what is in
    -- it is two different ranks. Cellular life gets its domain - Bacteria, Archaea, Eukaryota,
    -- which `rank` calls 'domain' since NCBI retired the word superkingdom. Viruses get their
    -- *realm* instead: Riboviria, Duplodnaviria, Varidnaviria and nine more. The string 'Viruses'
    -- never appears here, so `WHERE superkingdom = 'Viruses'` silently returns nothing; viruses are
    -- the descendants of taxid 10239, whose own rank is 'acellular root'. Empty for the ~40,000
    -- taxa that hang off unclassified and artificial-sequence branches.
    superkingdom LowCardinality(String),
    retrieved_at DateTime,

    -- Full-text search over `name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX name_text(name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(name)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY taxid
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
