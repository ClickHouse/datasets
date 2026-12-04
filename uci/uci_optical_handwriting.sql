-- Optical Recognition of Handwritten Digits (Alpaydin and Kaynak, 1998): 5,620 handwritten
-- digits from 43 people, each a 32 x 32 bitmap reduced to an 8 x 8 grid of counts.
--
--     SELECT digit, count(), round(avg(arraySum(pixels)), 1) AS ink
--     FROM datasets.uci_optical_handwriting GROUP BY digit ORDER BY digit
--
-- Each of the 64 values is the number of black pixels in one 4 x 4 block of the original, so
-- 0 to 16, row by row from the top left: pixels[8 * y + x + 1]. This is the dataset scikit-learn
-- ships as load_digits - its 1,797 images are optdigits.tes. The split is by writer: the 3,823
-- training digits are by 30 people and the 1,797 test digits by 13 others, so testing measures
-- how well a model reads handwriting it has never seen. The repository calls it optdigits.
ATTACH TABLE datasets.uci_optical_handwriting UUID '6b25f86f-8d4d-5e8b-870d-4986651430ab'
(
    file LowCardinality(String) COMMENT 'optdigits.tra (training, 30 writers) or optdigits.tes (testing, 13 others)',
    row UInt16 COMMENT 'Line number in the file, from 1',
    pixels Array(UInt8) COMMENT '64 block counts, 0 to 16, row-major from the top left',
    digit UInt8
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
