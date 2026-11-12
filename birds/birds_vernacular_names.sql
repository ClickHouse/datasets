-- Common names of every taxon in the GBIF backbone, in every language it has one.
-- birds.vernacularname is the English name from here, resolved when the observations are loaded.
--
-- Keyed on the **scientific name**, not on a taxon key, and that is a repair rather than a
-- preference. GBIF's occurrence snapshots now carry alphanumeric taxon keys ('MMYJ'), while the
-- most recent published backbone archive - 2023-08-28, still the one `current/` points at - has
-- numeric taxonIDs. The two no longer join. The canonical name does, so the loader reads
-- Taxon.tsv alongside VernacularName.tsv to put one here.
ATTACH TABLE datasets.birds_vernacular_names UUID '4e622b8a-4849-5dd9-9c74-c4bf683726c1'
(
    scientificname String,                      -- the backbone's canonical name; joins birds.species
    taxonkey String,                            -- the backbone's own taxonID, kept for provenance
    language LowCardinality(String),
    name String,
    countrycode LowCardinality(String),
    source String
)
ENGINE = MergeTree
ORDER BY (scientificname, language, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
