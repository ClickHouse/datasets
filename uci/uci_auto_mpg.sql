-- Auto MPG (Quinlan, 1993, from the StatLib library): fuel consumption of cars from the 1970
-- to 1982 model years.
--
--     SELECT model_year, round(avg(mpg), 1) AS mpg FROM datasets.uci_auto_mpg
--     WHERE file = 'auto-mpg.data' GROUP BY model_year ORDER BY model_year
--
-- Two files. auto-mpg.data is the 398 cars everyone uses; auto-mpg.data-original is the 406
-- StatLib published, eight of which have no mpg and were dropped to make the first. Six cars have
-- no horsepower in either ('?' in one, 'NA' in the other); those, and the eight, are NULL here.
--
-- The columns are separated by runs of spaces and the name is quoted after a tab, so the files
-- are not CSV; the loader parses each line. The UCI API lists the variables in a different order
-- from the file (displacement first); the order here is the file's.
ATTACH TABLE datasets.uci_auto_mpg UUID '5ab1713e-87d2-5e06-ac3a-b048ccc68636'
(
    file LowCardinality(String) COMMENT 'auto-mpg.data (398) or auto-mpg.data-original (406)',
    row UInt16 COMMENT 'Line number in the file, from 1',
    mpg Nullable(Float32) COMMENT 'Miles per US gallon; NULL for the eight cars only the original file has',
    cylinders UInt8,
    displacement Float32 COMMENT 'cubic inches',
    horsepower Nullable(Float32),
    weight Float32 COMMENT 'pounds',
    acceleration Float32 COMMENT 'seconds from 0 to 60 mph',
    model_year UInt8 COMMENT '70 to 82, i.e. 1970 to 1982',
    origin UInt8 COMMENT '1 USA, 2 Europe, 3 Japan',
    car_name String
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
