-- Letter Recognition (Frey and Slate, 1991): 20,000 images of the 26 capital letters in twenty
-- fonts, randomly distorted, each reduced to sixteen integer statistics scaled 0 to 15.
--
--     SELECT letter, round(avg(width), 2) AS width, round(avg(onpix), 2) AS ink
--     FROM datasets.uci_letter_recognition GROUP BY letter ORDER BY width
--
-- The images themselves were never published, only these features. The paper trained on the
-- first 16,000 rows and tested on the last 4,000, which is what `row` is for.
ATTACH TABLE datasets.uci_letter_recognition UUID '94ad5354-263e-5c08-a4d9-fee7c73dfd68'
(
    row UInt16 COMMENT 'Line number in letter-recognition.data, from 1',
    letter LowCardinality(String) COMMENT 'A to Z',
    x_box UInt8 COMMENT 'Horizontal position of the bounding box',
    y_box UInt8 COMMENT 'Vertical position of the bounding box',
    width UInt8 COMMENT 'Width of the box',
    high UInt8 COMMENT 'Height of the box',
    onpix UInt8 COMMENT 'Total number of on pixels',
    x_bar UInt8 COMMENT 'Mean x of the on pixels in the box',
    y_bar UInt8 COMMENT 'Mean y of the on pixels in the box',
    x2bar UInt8 COMMENT 'Mean x variance',
    y2bar UInt8 COMMENT 'Mean y variance',
    xybar UInt8 COMMENT 'Mean x y correlation',
    x2ybr UInt8 COMMENT 'Mean of x * x * y',
    xy2br UInt8 COMMENT 'Mean of x * y * y',
    x_ege UInt8 COMMENT 'Mean edge count, left to right',
    xegvy UInt8 COMMENT 'Correlation of x-ege with y',
    y_ege UInt8 COMMENT 'Mean edge count, bottom to top',
    yegvx UInt8 COMMENT 'Correlation of y-ege with x'
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
