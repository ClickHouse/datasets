-- The vectors themselves, as numbers.
--
-- 1024 bytes a descriptor, byte-quantised by the authors from DINOv2 ViT-L/14's float output.
-- The distribution is the interesting part: these are not uniform random bytes, which is why
-- nearest-neighbour search works at all, but they are close enough to it that compressing
-- them is pointless - hence CODEC(NONE) on the column and ten terabytes on disk.
SELECT id,
       length(vector) AS dims,
       arrayMin(vector) AS min_byte,
       arrayMax(vector) AS max_byte,
       round(arrayAvg(vector), 2) AS mean_byte,
       round(sqrt(arraySum(arrayMap(x -> pow(toFloat64(x) - arrayAvg(vector), 2), vector)) / 1024), 2) AS sd,
       arraySlice(vector, 1, 12) AS first_12
FROM dino10b_queries
WHERE id < 5
ORDER BY id;
