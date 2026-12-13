-- Searching on a quarter of the dimensions.
--
-- The column is `QBit(Int8, 1536, 256)`: the stride of 256 puts each block of 256 dimensions
-- into its own streams on disk, so a query that asks for 384 dimensions reads those streams
-- and never touches the other four fifths of the column.
--
-- This only works because the embeddings were rotated before they were stored. A random
-- rotation spreads the information evenly, which makes the first N dimensions a
-- Johnson-Lindenstrauss projection of the whole vector rather than an arbitrary slice of it.
-- Measured over 20 probes, recall@10 at 8 bits: 100% on all 1536 dimensions, 90.5% on 768,
-- 84.0% on 256.
WITH
    (SELECT vector FROM dbpedia WHERE title = 'Alan Turing') AS target,
    (SELECT quantizeBFloat16ToInt8((randomHadamardTransform(target, 1) * sqrt(1536))::Array(BFloat16))) AS probe
SELECT title,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 8, 256), 4) AS dims_256,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 8, 768), 4) AS dims_768,
       round(cosineDistanceTransposedQuantized(vector_qbit, probe, 8, 1536), 4) AS dims_1536,
       round(cosineDistance(vector, target), 4) AS exact
FROM dbpedia
ORDER BY cosineDistanceTransposedQuantized(vector_qbit, probe, 8, 256) ASC
LIMIT 1000;
