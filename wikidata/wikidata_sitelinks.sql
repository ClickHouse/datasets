-- Which page on which wiki each entity is about. This is the table that makes an interlanguage
-- link work: `Q42` is `Douglas Adams` on enwiki, `ダグラス・アダムズ` on jawiki, and the sidebar
-- of each is built by looking up the other.
--
-- It is also the bridge to the rest of this collection. `site = 'enwiki'` and `title` join to
-- `datasets.wikipedia` (`wiki`, `title`); `site = 'commonswiki'` joins to Commons.
--
-- Titles are in display form with spaces, not the underscored URL form. `badges` marks the
-- articles a community has assessed - `Q17437798` is a featured article, `Q17437796` a good one.
ATTACH TABLE datasets.wikidata_sitelinks UUID '9bd7787a-59fa-5189-a22b-778345708192'
(
    entity String,
    site LowCardinality(String) COMMENT 'enwiki, dewikiquote, commonswiki, ...',
    title String COMMENT 'Display form, with spaces',
    badges Array(LowCardinality(String)) COMMENT 'Featured/good article markers, as Q-ids'
)
ENGINE = MergeTree
ORDER BY (entity, site)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
