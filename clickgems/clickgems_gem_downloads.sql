-- RubyGems.org's download counters as they stand: one row per version (version_id) and one per gem
-- (version_id = 0), from the weekly public database dump. rubygem_id = 0 and version_id = 0 is the
-- grand total. Join to clickgems_rubygems on rubygem_id and clickgems_versions on version_id.
--
-- Loaded straight from github.com/rubygems/rubygems-org-db-dumps (MIT), which exports seven tables
-- of the dump RubyGems.org publishes every week (rubygems.org/pages/data) as CSV; its DUMP file
-- names the dump. Replaced whole every week.
ATTACH TABLE datasets.clickgems_gem_downloads UUID 'e7820727-6ba4-5fdb-835e-d14880c4b792'
(
    id UInt32,
    rubygem_id UInt32,
    version_id UInt32,
    count UInt64
)
ENGINE = MergeTree
ORDER BY (rubygem_id, version_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
