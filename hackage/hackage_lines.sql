-- Every line of every text file of every Haskell package, at its newest preferred version.
-- One row per line.
--
-- Haskell, and what Haskell packages carry with it: the .cabal file that declares each one,
-- the C of the bindings that reach out to a system library, Alex and Happy grammars, and the
-- literate sources where the prose is the file and the code is indented inside it.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.hackage_lines UUID '28035518-47aa-5512-b169-45cb42145b6d'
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
