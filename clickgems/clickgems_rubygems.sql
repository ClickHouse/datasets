-- Every gem name RubyGems.org has, with its id: what clickgems_gem_downloads and clickgems_versions
-- refer to. From the weekly public database dump, through github.com/rubygems/rubygems-org-db-dumps
-- (MIT). indexed is false for a gem with no installable version left. Replaced whole every week.
ATTACH TABLE datasets.clickgems_rubygems UUID '52a4b131-ac11-5042-a94a-a9058e20737e'
(
    id UInt32,
    name String,
    created_at Nullable(DateTime64(6)),
    updated_at Nullable(DateTime64(6)),
    indexed Nullable(Bool),
    organization_id Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (name, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
