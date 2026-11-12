-- The load ledger: which of the fifty chunks are in, and where each one starts.
--
-- `first_id` is the id the chunk's first vector was given, and it must be the running total of
-- everything before it - the subsets are prefixes of the id order, so a gap or an overlap
-- would silently invalidate every published ground-truth answer. The monitor checks exactly
-- that; this is the same thing to look at.
SELECT file,
       target,
       first_id,
       vectors,
       formatReadableSize(bytes) AS size,
       loaded_at
FROM dino10b_files FINAL
ORDER BY target, first_id;
