-- Every line of every text file of every PyPI source distribution. One row per line.
--
-- Python, and everything Python reaches for when Python is not enough: the C of the extension
-- modules, the Cython that generates it, the Fortran under the numerical libraries, and the
-- JavaScript that arrives whenever a package has a web interface.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.pypi_lines UUID 'bca58ca0-e33d-5e06-aae2-d5d2d6f5797e'
(
    name String,
    version String,
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (name, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
