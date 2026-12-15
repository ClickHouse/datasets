-- Every version of every gem ever pushed to RubyGems.org, yanked ones included (yanked_at), with
-- the gemspec fields the database keeps: authors, summary, description, licenses, platform,
-- requirements, size, sha256 and so on. From the weekly public database dump, through
-- github.com/rubygems/rubygems-org-db-dumps (MIT). Replaced whole every week.
--
-- number and platform are what clickgems_downloads calls version and platform. metadata is the
-- gemspec metadata hash as PostgreSQL prints hstore ("source_code_uri"=>"https://..."), kept as
-- text.
ATTACH TABLE datasets.clickgems_versions UUID '43f2889a-2182-5f6a-b634-00cc752170ee'
(
    id UInt32,
    authors Nullable(String),
    description Nullable(String),
    number Nullable(String),
    rubygem_id UInt32,
    built_at Nullable(DateTime64(6)),
    updated_at Nullable(DateTime64(6)),
    summary Nullable(String),
    platform LowCardinality(Nullable(String)),
    created_at Nullable(DateTime64(6)),
    indexed Nullable(Bool),
    prerelease Nullable(Bool),
    position Nullable(UInt32),
    latest Nullable(Bool),
    full_name Nullable(String),
    licenses Nullable(String),
    size Nullable(UInt64),
    requirements Nullable(String),
    required_ruby_version LowCardinality(Nullable(String)),
    sha256 Nullable(String),
    metadata Nullable(String),
    required_rubygems_version LowCardinality(Nullable(String)),
    yanked_at Nullable(DateTime64(6)),
    pusher_id Nullable(UInt32),
    canonical_number Nullable(String),
    cert_chain Nullable(String),
    pusher_api_key_id Nullable(UInt32),
    gem_platform LowCardinality(Nullable(String)),
    gem_full_name Nullable(String),
    spec_sha256 Nullable(String),
    info_checksum_v2 Nullable(String),
    yanked_info_checksum_v2 Nullable(String),
    ruby_abi LowCardinality(Nullable(String)),
    content_address Nullable(String)
)
ENGINE = MergeTree
ORDER BY (rubygem_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
