-- Fashion-MNIST: Zalando's drop-in replacement for MNIST, clothes instead of digits.
--
-- 70,000 product photos from Zalando's catalogue, cut down to 28 x 28 greyscale and split
-- 60,000 / 10,000 exactly as MNIST is, with ten classes, so that any code written for MNIST runs
-- on it unchanged. Xiao, Rasul and Vollgraf (2017) made it because MNIST had become too easy:
-- a linear classifier gets 92% of MNIST and much less of this.
--
--     -- The classes are balanced: 6,000 training and 1,000 test images each.
--     SELECT label, label_name, countIf(split = 'train') AS train, countIf(split = 'test') AS test
--     FROM datasets.fashion_mnist GROUP BY label, label_name ORDER BY label
--
-- Same pixel layout as `mnist`: 784 bytes, row-major, 0 background to 255. The background is 0,
-- so the photos come out as light garments on black, the way the dataset's own sprite draws them.
-- The label names are the ten the repository documents, in label order.
ATTACH TABLE datasets.fashion_mnist UUID '4968803c-d868-5db5-9760-82b936179eb8'
(
    split LowCardinality(String) COMMENT '''train'' (60,000) or ''test'' (10,000)',
    id UInt32 COMMENT 'Position in the source file, from 0',
    label UInt8 COMMENT '0 to 9',
    label_name LowCardinality(String) COMMENT 'T-shirt/top, Trouser, Pullover, Dress, Coat, Sandal, Shirt, Sneaker, Bag, Ankle boot',
    pixels String COMMENT '28 x 28 bytes, row-major, 0 background to 255'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
