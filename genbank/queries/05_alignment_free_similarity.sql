-- Alignment-free similarity: ngramDistance compares the 4-gram profiles of two strings, which for
-- DNA is a k-mer spectrum distance - 0 for identical composition, 1 for nothing in common. Here,
-- the phage genomes closest to bacteriophage lambda (J02459.1) by that measure, without aligning
-- anything. The lambdoid relatives come first. ngramDistance takes at most 32,768 bytes, so the
-- first 32 kb of each genome are compared - two thirds of lambda's 48.5 kb.
WITH (SELECT sequence FROM datasets.genbank_records WHERE accession = 'J02459.1') AS lambda
SELECT
    accession,
    organism,
    length,
    round(ngramDistance(substring(sequence, 1, 32768), substring(lambda, 1, 32768)), 4) AS distance
FROM datasets.genbank_records
WHERE division = 'PHG' AND length BETWEEN 30000 AND 70000
ORDER BY distance
LIMIT 1000;
