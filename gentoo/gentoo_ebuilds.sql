-- One row per ebuild - that is, per package VERSION - of which there are 33,601.
--
-- Gentoo keeps several versions of a package in the tree at once, each with its own
-- architecture keywords, and that is the point of this table rather than `gentoo_packages`:
-- `sys-devel/gcc` is not one row, it is every GCC a Gentoo user can choose between.
--
-- `keywords` is the raw field. `stable_arches` are the entries with no sigil - tested, and
-- what a stable system installs. `testing_arches` are the `~arch` entries, where it builds
-- but has not been through the stabilisation process. An entry of `-arch` means known not to
-- work there and is in `keywords` only.
--
-- EMPTY KEYWORDS IS MEANINGFUL AND COMMON. A live ebuild - version `9999`, built from
-- upstream's git HEAD - carries no keywords at all by convention, so it is never installed
-- by accident. 7,939 of the 33,601 are like that.
--
-- EVERYTHING HERE IS BEST EFFORT. An ebuild is bash, not a data format. The flat
-- `NAME="value"` assignments are read directly and nothing executes the file, so a value
-- assembled in a function, interpolated from `${PV}`, or set by an inherited eclass is not
-- resolved: 12.9% of ebuilds have no `SLOT` line of their own because their eclass sets it,
-- and 18.1% no `HOMEPAGE`. Empty means "not stated flatly in this file", not "absent".
ATTACH TABLE datasets.gentoo_ebuilds UUID '1a3214f4-7360-5ce6-9cc5-1c79b3c7a755'
(
    category LowCardinality(String),
    package String,
    version String,
    eapi LowCardinality(String),
    slot String,
    keywords Array(String),
    stable_arches Array(String),
    testing_arches Array(String),
    licenses Array(String),
    inherit Array(String),
    iuse Array(String),
    description String,
    homepage String,
    path String,
    lines UInt32
)
ENGINE = MergeTree
ORDER BY (category, package, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
