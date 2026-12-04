-- EMNIST: NIST's handwritten letters and digits in MNIST's format, all six splits.
--
-- Cohen, Afshar, Tapson and van Schaik (2017) ran MNIST's conversion over the whole of NIST
-- Special Database 19 - letters as well as digits - and published six ways of cutting the result:
--
--     byclass    814,255   62 classes: 10 digits, 26 upper and 26 lower case letters, unbalanced
--     bymerge    814,255   47 classes: byclass with the 15 letters whose cases look alike merged
--     balanced   131,600   the 47 bymerge classes, 2,800 each
--     letters    145,600   26 classes, upper and lower case merged, balanced
--     digits     280,000   10 classes, balanced
--     mnist       70,000   10 classes, a new MNIST-sized set (not MNIST's digits)
--
-- They overlap - byclass and bymerge are the same images labelled two ways, and the others are
-- drawn from them - so the table holds 2,255,710 rows and far fewer distinct images; `split_name`
-- picks one. Each has its own label numbering: `chars` is what the label means in that split, from
-- the split's mapping file - one character, or two for a merged class ('Cc' in letters).
--
--     SELECT split_name, split, count(), uniqExact(label) FROM datasets.emnist GROUP BY ALL ORDER BY ALL
--
-- The source stores every image transposed - drawn as it comes, an R is mirrored and lying on its
-- side, which every EMNIST tutorial has a line to undo. The loader turns them upright, so `pixels`
-- has the same row-major layout as every other table here: pixel (x, y) is byte y * 28 + x.
ATTACH TABLE datasets.emnist UUID '84abdb8d-067d-5bfd-a38e-ee4d72fa8e89'
(
    split_name LowCardinality(String) COMMENT 'byclass, bymerge, balanced, letters, digits or mnist',
    split LowCardinality(String) COMMENT '''train'' or ''test''',
    id UInt32 COMMENT 'Position in the source file, from 0',
    label UInt8 COMMENT 'The class number, in this split''s own numbering',
    chars LowCardinality(String) COMMENT 'What the label stands for in this split: one character, or both cases of a merged letter',
    pixels String COMMENT '28 x 28 bytes, row-major (turned upright from the source), 0 background to 255 ink'
)
ENGINE = MergeTree
ORDER BY (split_name, split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
