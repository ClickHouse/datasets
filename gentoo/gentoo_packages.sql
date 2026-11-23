-- One row per package in the Gentoo portage tree: 19,474 of them across 174 categories.
--
-- A RECIPE corpus, like `homebrew`. An ebuild says where upstream's tarball is and how to
-- build it; the code it builds is somebody else's and is not here.
--
-- What Gentoo has that nothing else in the collection does is `stable_arches`. Gentoo is a
-- source distribution maintained for sixteen architectures at once, and a package is marked
-- per-architecture as stable, testing, or not supported at all. That makes this tree an
-- unusually honest record of which hardware the free software world still actually builds on.
--
-- `maintainers` is from `metadata.xml`, which every one of the 19,474 packages has. A
-- maintainer of `<nobody>` or an empty list means the package is maintainer-needed: nobody
-- has claimed it, and in Gentoo that is said out loud rather than inferred from silence.
--
-- `inherit` is the union of the eclasses the package's ebuilds pull in - the shared build
-- logic that makes an ebuild short. `eapis` is the set of EBUILD API versions in use, which
-- is how to find the parts of the tree nobody has modernised.
ATTACH TABLE datasets.gentoo_packages UUID '20144052-7435-5995-b79d-6a4cd330659b'
(
    category LowCardinality(String),
    package String,
    ebuilds UInt32,
    versions Array(String),
    description String,
    homepage String,
    licenses Array(String),
    eapis Array(String),
    inherit Array(String),
    stable_arches Array(String),
    maintainers Array(String),
    maintainer_types Array(String),
    upstream_remote_ids Array(String),
    lines UInt64
)
ENGINE = MergeTree
ORDER BY (category, package)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
