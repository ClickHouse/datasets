-- Every label, description and alias in every language: around two billion strings, and the
-- reason Wikidata is usable by anyone who does not read English.
--
-- One row is (entity, kind, language, value). `kind` is `label` (one per language - the name),
-- `description` (one per language - the disambiguating phrase, "English writer and humorist")
-- or `alias` (any number per language - the other names it goes by).
--
-- `mul` is a language code and the most important one to know about. Wikidata added it in 2024
-- for labels that are identical in every language - a person's name, a chemical formula - and
-- moved them out of the per-language entries: 20.8 million entities have a `mul` label and 10.7
-- million of those have no `en` label at all. Q42's English label does not exist; `mul` holds
-- "Douglas Adams". A query that filters `language = 'en'` silently loses them.
--
-- Descriptions outnumber labels several times over and the reason is bots: a scholarly article
-- item gets "scientific article published on 08 April 2020" generated into eighty languages at
-- once, while its label exists only in English. Filtering `kind = 'label'` is usually what you
-- want; the description count is a statement about automation, not about coverage.
--
-- The bloom filter on `value` makes an exact-match lookup - "which entity is labelled Douglas
-- Adams" - a seek rather than a scan of two billion rows. It does nothing for LIKE.
ATTACH TABLE datasets.wikidata_terms UUID 'a0d3d108-5314-5ee7-9675-de22d9474420'
(
    entity String,
    kind LowCardinality(String) COMMENT 'label, description or alias',
    language LowCardinality(String) COMMENT 'Wikimedia language code - en, de, zh-hans, nan-hani',
    value String,
    INDEX value_lookup value TYPE bloom_filter(0.01) GRANULARITY 8
)
ENGINE = MergeTree
ORDER BY (entity, kind, language)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
