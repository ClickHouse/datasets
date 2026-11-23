-- One row per Go module, at the newest release version. About 2.47 million of them.
--
-- Go has no registry. A module is a VCS repository at a tag, and `proxy.golang.org` is a
-- caching mirror of every one that anybody has ever asked for - which is why the module path
-- IS a URL, and why the same repository can appear many times over as submodules.
--
-- `version` may be a semver tag or a PSEUDO-VERSION: `v0.0.0-20190404164418-38d8ce5564a5`
-- encodes a commit date and hash for a module that has never been tagged. Those sort below
-- any real release of the same major version, which is deps.dev's ordering and not something
-- reimplemented here. A module whose newest version is a pseudo-version has never cut a
-- release in its life.
--
-- `+incompatible` is Go's marker for a module at v2 or above that never adopted the
-- `/v2` path suffix the module system requires. It is a permanent note of a migration that
-- did not happen.
ATTACH TABLE datasets.go_modules UUID 'ab9a2f9f-7488-580e-85c9-a0d75ef4225d'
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
