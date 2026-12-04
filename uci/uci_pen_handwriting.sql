-- Pen-Based Recognition of Handwritten Digits (Alpaydin and Alimoglu, 1998): 10,992 digits
-- written on a pressure-sensitive tablet by 44 people, each resampled to eight points of its pen
-- trajectory.
--
--     SELECT digit, round(avg(x[1]), 1) AS start_x, round(avg(y[1]), 1) AS start_y
--     FROM datasets.uci_pen_handwriting GROUP BY digit ORDER BY digit
--
-- The trajectory of each digit is resampled to eight points spaced evenly along its length and
-- scaled so the larger of its two ranges spans 0 to 100; (x[i], y[i]) is the i-th point in the
-- order the pen drew it. The file interleaves them, x1 y1 x2 y2 ...; here they are two arrays.
-- The split is by writer, 30 for training (7,494) and 14 others for testing (3,498). The
-- repository calls it pendigits.
ATTACH TABLE datasets.uci_pen_handwriting UUID '22305472-de0e-58fe-9e41-17ef48c72c21'
(
    file LowCardinality(String) COMMENT 'pendigits.tra (training, 30 writers) or pendigits.tes (testing, 14 others)',
    row UInt16 COMMENT 'Line number in the file, from 1',
    x Array(UInt8) COMMENT 'Eight x coordinates in drawing order, 0 to 100',
    y Array(UInt8) COMMENT 'Eight y coordinates in drawing order, 0 to 100',
    digit UInt8
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
