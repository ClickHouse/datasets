-- Covertype (Blackard and Dean, 1998): the dominant tree cover of 581,012 30 x 30 m cells of the
-- Roosevelt National Forest in Colorado, from cartographic variables alone - no imagery.
--
--     SELECT cover_type, count(), round(avg(elevation)) AS elevation
--     FROM datasets.uci_covertype GROUP BY cover_type ORDER BY cover_type
--
-- The file has 55 columns: ten measurements, four 0/1 columns for the wilderness area, forty for
-- the soil type, and the cover type. The one-hot groups are kept as arrays - exactly what the
-- file has, in its order - and `wilderness_area` and `soil_type` are the position of the one set,
-- 1-based, as the dataset's documentation numbers them. Every row has exactly one of each.
--
-- The classes are very unbalanced: spruce/fir (1) and lodgepole pine (2) are 85% of the cells,
-- cottonwood/willow (4) is 2,747 of them. The documentation's split is by position - the first
-- 11,340 rows for training, the next 3,780 for validation, the last 565,892 for testing - which
-- is why `row` is kept.
ATTACH TABLE datasets.uci_covertype UUID 'cc39e1a2-46b3-5441-bf9a-ca63cbb1abb4'
(
    row UInt32 COMMENT 'Line number in covtype.data, from 1',
    elevation UInt16 COMMENT 'metres',
    aspect UInt16 COMMENT 'degrees azimuth',
    slope UInt8 COMMENT 'degrees',
    horizontal_distance_to_hydrology UInt16 COMMENT 'metres to the nearest surface water',
    vertical_distance_to_hydrology Int16 COMMENT 'metres, negative below the water',
    horizontal_distance_to_roadways UInt16 COMMENT 'metres',
    hillshade_9am UInt8 COMMENT '0 to 255 at the summer solstice',
    hillshade_noon UInt8,
    hillshade_3pm UInt8,
    horizontal_distance_to_fire_points UInt16 COMMENT 'metres to the nearest wildfire ignition point',
    wilderness_area_onehot Array(UInt8) COMMENT 'Four 0/1 columns: Rawah, Neota, Comanche Peak, Cache la Poudre',
    soil_type_onehot Array(UInt8) COMMENT 'Forty 0/1 columns, the USFS ELU soil types in covtype.info order',
    cover_type UInt8 COMMENT '1 spruce/fir, 2 lodgepole pine, 3 ponderosa pine, 4 cottonwood/willow, 5 aspen, 6 Douglas-fir, 7 krummholz',
    wilderness_area UInt8 ALIAS indexOf(wilderness_area_onehot, 1),
    soil_type UInt8 ALIAS indexOf(soil_type_onehot, 1)
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
