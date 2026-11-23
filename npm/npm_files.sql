-- Every file in every npm package, including the ones that did not become lines.
--
-- The inventory; `npm_lines` is the corpus. `skipped` says why a file has no lines -
-- `binary` (holds a NUL), `too_large` (over 1 MiB), `not_utf8`.
--
-- An npm tarball always wraps its contents in a directory called `package/`, whatever the
-- package is called, and that wrapper is stripped - so `index.js` is `index.js`.
--
-- npm is where the published artefact and the source diverge most of any registry here. A
-- package is whatever `npm publish` was told to include, and for a large share of the
-- registry that is the BUILD OUTPUT and not the input: minified bundles, transpiled
-- JavaScript, and `.d.ts` files generated from TypeScript that is not shipped. `skipped` and
-- `language` together are how to see that rather than assume it.
ATTACH TABLE datasets.npm_files UUID '1f3a23bc-94e4-51c4-a02b-fb77cce8994b'
(
    name String,
    version String,
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (name, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
