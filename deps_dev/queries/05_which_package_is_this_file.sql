-- Given a file's SHA-256, which published artefact it is.
--
-- The sort key starts with the hash, so this is a point lookup in 872 million hashes. It is the
-- query the table exists for: you have a jar or a tarball or a wheel out of a container image,
-- and you want to know what it claims to be. All four of MD5, SHA-1, SHA-256 and SHA-512 are
-- here for every artefact, so any of them works.
SELECT hash_type, system, name, version
FROM deps_dev_package_version_hashes
WHERE hash = upper('6717d45f06049fadbe6b82cf4868bb7bc59eaf422671a1863e5521f57e5c129f')
ORDER BY system, name, version;
