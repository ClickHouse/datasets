-- Car Evaluation (Bohanec and Rajkovic, 1988): every combination of six car attributes, and the
-- acceptability a hand-built hierarchical decision model assigned it.
--
--     SELECT safety, class, count() FROM datasets.uci_car_evaluation GROUP BY ALL ORDER BY ALL
--
-- It is not a sample of anything. 4 x 4 x 4 x 3 x 3 x 3 = 1,728 rows is every combination of the
-- attribute values exactly once, so the "task" is to recover the expert's rules - and a car with
-- low safety or seats for two is unacc whatever else it has, which you can see in one GROUP BY.
ATTACH TABLE datasets.uci_car_evaluation UUID 'b50242cc-eeb0-53d3-a202-f0a67d82437a'
(
    row UInt16 COMMENT 'Line number in car.data, from 1',
    buying LowCardinality(String) COMMENT 'Buying price: vhigh, high, med, low',
    maint LowCardinality(String) COMMENT 'Maintenance price: vhigh, high, med, low',
    doors LowCardinality(String) COMMENT '2, 3, 4, 5more',
    persons LowCardinality(String) COMMENT '2, 4, more',
    lug_boot LowCardinality(String) COMMENT 'Boot size: small, med, big',
    safety LowCardinality(String) COMMENT 'low, med, high',
    class LowCardinality(String) COMMENT 'unacc, acc, good, vgood'
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
