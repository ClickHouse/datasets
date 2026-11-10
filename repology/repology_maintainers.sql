-- The 340,660 package maintainers, with what each of them maintains and how much of it is
-- behind upstream.
--
-- The key is an address, because that is the only identifier distributions agree on: a
-- maintainer is whatever string appears in Debian's `Maintainer:` field, FreeBSD's
-- `MAINTAINER=`, an RPM changelog, a PKGBUILD comment. Repology lower-cases it and nothing
-- else. The same person with two addresses is two rows here, and there is no way to tell.
--
-- Fifty thousand of these are not addresses. Where a repository publishes a user name instead
-- of an address, Repology writes `name@<index>` - 31,568 `@aur`, 11,715 `@openvsx`, 7,135
-- `@cpan`, and smaller numbers of `@github`, `@spack`, `@macports`, `@cygwin`, `@termux`. Where
-- a repository names nobody at all it writes `fallback-mnt-<repo>@repology`, and that one is
-- the largest maintainer in the table: `fallback-mnt-nix@repology` holds 83,687 projects,
-- which is nixpkgs saying that most of nixpkgs has no named maintainer.
--
-- 61% of the rows are orphaned: `num_packages = 0` and `orphaned_at` set, meaning the address
-- no longer appears in any repository. They are kept so that history queries still resolve.
-- Filter on `orphaned_at IS NULL` for the 134,214 people maintaining something today.
--
-- These are work addresses published in the package metadata of every distribution that has a
-- maintainer field, and republished by Repology on a page per maintainer. They are here for
-- the same reason: you cannot ask who maintains what without them.
ATTACH TABLE datasets.repology_maintainers UUID '7776e1a0-2d97-579c-96b0-55f13399749d'
(
    maintainer String COMMENT 'The address, lower-cased. A @repology suffix means Repology invented it because the repository names nobody',
    num_packages UInt32,
    num_packages_newest UInt32,
    num_packages_outdated UInt32,
    num_packages_ignored UInt32,
    num_packages_unique UInt32,
    num_packages_devel UInt32,
    num_packages_legacy UInt32,
    num_packages_incorrect UInt32,
    num_packages_untrusted UInt32,
    num_packages_noscheme UInt32,
    num_packages_rolling UInt32,
    num_packages_vulnerable UInt32,
    num_projects UInt32,
    num_projects_newest UInt32,
    num_projects_outdated UInt32,
    num_projects_problematic UInt32,
    num_projects_vulnerable UInt32,
    num_repos UInt16 COMMENT 'How many repositories this address maintains packages in',
    counts_per_repo String COMMENT 'JSON: per repository, [total, newest, outdated, problematic, vulnerable]',
    projects_per_category String COMMENT 'JSON: how many projects in each category the repositories put them in',
    first_seen DateTime('UTC'),
    orphaned_at Nullable(DateTime('UTC')) COMMENT 'When the address stopped appearing anywhere; NULL for an active maintainer'
)
ENGINE = MergeTree
ORDER BY maintainer
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
