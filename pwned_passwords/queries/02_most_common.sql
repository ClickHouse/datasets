-- The most reused passwords in the corpus. The hashes are one-way, so these are the ones whose
-- plaintext is already known from published crackings - the point is the shape of the distribution.
SELECT hash, count AS times_seen
FROM pwned_passwords
ORDER BY count DESC
LIMIT 1000;
