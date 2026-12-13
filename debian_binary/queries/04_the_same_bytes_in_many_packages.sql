-- The files that ship in the most packages, byte for byte. `sha256` is the hash of the whole
-- file, so equal hashes are equal files, whatever they are called and wherever they live.
--
-- License texts, vendored JavaScript, icons and fonts that every package bundles its own copy
-- of - the duplication a shared package (or a symlink) would have removed.
SELECT
    hex(sha256) AS sha256_hex,
    any(size) AS file_size,
    uniqExact(package) AS packages,
    count() AS copies,
    formatReadableSize(any(size) * count()) AS total,
    any(path) AS example_path
FROM debian_binary_files
WHERE member = 'data' AND type = 'file' AND size > 1024
GROUP BY sha256
ORDER BY packages DESC
LIMIT 1000;
