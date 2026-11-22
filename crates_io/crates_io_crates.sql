-- One row per crate currently on crates.io, at its newest version, from the registry's own
-- database dump.
--
-- crates.io publishes `db-dump.tar.gz` daily: a 2.3 GB export of its PostgreSQL database as CSV,
-- holding every crate, every version, every owner, every dependency and every download count.
-- That removes the enumeration problem entirely - no scraping, no pagination, no API budget -
-- and it is why this dataset knows things the others do not, like how many times a crate has
-- been downloaded and who is allowed to publish it.
--
-- Newest version only, which for crates.io means the newest NON-YANKED version. A yanked
-- release stays downloadable so that existing lockfiles keep working, but Cargo will not pick
-- it for a new dependency, so it is not what the ecosystem means by "the current version".
-- `yanked_versions` counts how many a crate has, because a crate with many is telling you
-- something.
ATTACH TABLE datasets.crates_io_crates UUID '0103413b-15d9-50a8-a68d-0b26660b1f8c'
(
    name String,
    version String,
    description String,
    homepage String,
    repository String,
    documentation String,
    license String,
    keywords Array(LowCardinality(String)),
    categories Array(LowCardinality(String)),
    rust_version LowCardinality(String),
    edition LowCardinality(String),
    created_at DateTime,
    version_created_at DateTime,
    updated_at DateTime,
    downloads UInt64,
    version_downloads UInt64,
    total_versions UInt32,
    yanked_versions UInt32,
    crate_size UInt64,
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
