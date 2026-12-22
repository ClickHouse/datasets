-- MICrONS: the video behind microns_unit_responses, one row per frame: 256 x 144 pixels, 8-bit gray,
-- row by row. Pixel (x, y) is reinterpretAsUInt8(substring(image, y * 256 + x + 1, 1)).
ATTACH TABLE datasets.microns_stimulus UUID 'a3984a75-49ea-5cf9-9bd5-67db1b4b03fe'
(
    frame UInt32 COMMENT 'From 0',
    image String CODEC(ZSTD(3)) COMMENT '36,864 bytes'
)
ENGINE = MergeTree
ORDER BY frame
SETTINGS disk = 'datasets', index_granularity = 256, refresh_parts_interval = 2592000;
