-- One row per npm package, at the newest release version. 4,602,823 of them.
--
-- `name` is a plain String, not LowCardinality: at four and a half million distinct values a
-- low-cardinality dictionary is larger and slower than the raw column, which is the opposite
-- of the situation in `cran` at 26,000.
--
-- THE VERSION IS THE HIGHEST RELEASE, NOT THE `latest` DIST-TAG. Those are usually the same
-- thing and occasionally are not: a maintainer can point `latest` at an older version with
-- `npm dist-tag`, and `npm install` would then give you that. Resolving the tag properly
-- means one registry request per package - four and a half million of them - to learn
-- something that differs for a fraction of a percent. The highest release, by deps.dev's own
-- version ordering, is what is here; prereleases are excluded unless a package has nothing
-- else.
--
-- `deprecated` is npm's own deprecation message, empty when the version is not deprecated.
-- Unlike RubyGems there is no yanking: `npm unpublish` is restricted to the first 72 hours
-- and to packages nothing depends on, so almost everything ever published is still here.
ATTACH TABLE datasets.npm_packages UUID '5988495b-c111-5310-a8d2-aa9583e2808e'
(
    name String,
    version String,
    total_versions UInt32,
    description String,
    license String,
    deprecated String,
    published_at DateTime,
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
