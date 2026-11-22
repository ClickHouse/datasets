-- Every file in every source package of Debian unstable, including the ones that did not become
-- lines. The inventory; `debian_lines` is the corpus.
--
-- `archive` is the Debian-specific column and it is the useful one. A source package is two or
-- three tarballs and they are not the same kind of thing:
--
--   upstream             the .orig.tar.* - the upstream project's own release, untouched
--   upstream-<name>      an .orig-<name>.tar.* - an extra upstream component, vendored
--   debian               the .debian.tar.xz - Debian's packaging, which is only debian/
--   native               a native package's single tarball, debian/ included
--   diff                 a format 1.0 .diff.gz, stored as the one text file it is
--
-- So `WHERE archive = 'debian'` is every distribution patch, changelog and build rule in Debian
-- and nothing else, and `WHERE archive = 'upstream'` is the software as its authors shipped it.
-- That split does not exist in any language registry.
--
-- `skipped` is why a file has no lines: `binary` (holds a NUL), `too_large` (over 1 MiB),
-- `not_utf8`. Debian is where that matters most - the largest source package in the archive is
-- 3.3 GB of TeX fonts, and the inventory is how you can tell that from 3.3 GB of code.
ATTACH TABLE datasets.debian_files UUID '191657e2-951f-5f2d-8372-373633d8565b'
(
    package LowCardinality(String),
    version String,
    archive LowCardinality(String),
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (package, archive, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
