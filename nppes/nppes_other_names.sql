-- Additional names of organisation NPIs (the Other Name Reference File): doing-business-as
-- names, former legal names and other names, beyond the one in nppes_providers.
--
-- CMS NPPES Data Dissemination. Public domain (US government work, CMS-6060-N).
ATTACH TABLE datasets.nppes_other_names UUID '22066624-7a44-5df8-b6c2-34671f0eebf2'
(
    npi UInt64,
    other_organization_name String,
    name_type LowCardinality(String) COMMENT 'Doing business as, Former legal business name or Other name',
    created_date Nullable(Date),
    source_file LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY npi
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
