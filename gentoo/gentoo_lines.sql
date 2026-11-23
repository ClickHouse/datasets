-- Every line of the Gentoo portage tree. One row per line.
--
-- Thirty-three thousand build recipes in bash, plus the eclasses they inherit. `language`
-- names `Ebuild` and `Eclass` apart from `Shell` even though all three are bash, because
-- telling them apart is most of what this corpus is for: an ebuild is one package's recipe,
-- an eclass is the logic several thousand of them share.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.gentoo_lines UUID '6dc3c893-22a3-5165-b9ad-71261800d46c'
(
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
