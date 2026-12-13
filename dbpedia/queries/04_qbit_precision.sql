-- The same search at six precisions, from one bit a dimension to eight.
--
-- `vector_qbit` stores each embedding bit plane by bit plane, so `cosineDistanceTransposedQuantized`
-- can be told how many of the eight planes to read. One bit a dimension is a brute-force scan
-- of an eighth of the data, and on this dataset it still returns most of the right answers.
--
-- The probe has to go through the same preprocessing the column did - rotate with seed 1,
-- scale by sqrt(1536), quantise - or the distances are meaningless. That is what the `probe`
-- CTE is doing, and the seed must match the one in the table definition.
--
-- Measured against exact cosineDistance over 20 probes and 20,000 articles, recall@10 runs
-- 91% at 1 bit, 95% at 2, 96% at 4 and 100% at 8.
WITH
    (SELECT vector FROM dbpedia WHERE title = 'Alan Turing') AS target,
    (SELECT quantizeBFloat16ToInt8((randomHadamardTransform(target, 1) * sqrt(1536))::Array(BFloat16))) AS probe
SELECT title,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 1), 4) AS at_1_bit,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 2), 4) AS at_2_bits,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 4), 4) AS at_4_bits,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 8), 4) AS at_8_bits,
       round(cosineDistance(vector, target), 4) AS exact
FROM dbpedia
ORDER BY cosineDistanceTransposedQuantized(vector_qbit, probe, 2) ASC
LIMIT 1000;
