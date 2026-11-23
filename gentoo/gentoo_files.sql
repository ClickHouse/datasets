-- Every file in the portage snapshot, including the ones that did not become lines.
--
-- The inventory; `gentoo_lines` is the corpus. This is a whole tree rather than a set of
-- package archives, so beside the 33,601 ebuilds it holds the `metadata.xml` for every
-- package, the `Manifest` of upstream checksums, the patches under each package's `files/`,
-- and the profiles and eclasses that the tree is configured by.
--
-- `path` is relative to the tree root, so `app-editors/aee/aee-2.2.22.ebuild` joins to
-- `gentoo_ebuilds.path` exactly.
ATTACH TABLE datasets.gentoo_files UUID 'f3641f79-3073-5b96-b22a-1ccf9f28660d'
(
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
