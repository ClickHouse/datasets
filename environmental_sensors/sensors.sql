-- Sensor.Community: measurements of tens of thousands of citizen air-quality and weather sensors worldwide since 2015 (20+ billion rows).
ATTACH TABLE datasets.sensors UUID '2fe9f5d0-bb18-52ce-80e4-10ce05ab0d10'
(
    sensor_id UInt32 COMMENT 'Sensor.Community sensor id; passed 65535 in September 2021',
    sensor_type Enum8('other' = 0, 'BME280' = 1, 'BMP180' = 2, 'BMP280' = 3, 'DHT22' = 4, 'DS18B20' = 5, 'HPM' = 6, 'HTU21D' = 7, 'PMS1003' = 8, 'PMS3003' = 9, 'PMS5003' = 10, 'PMS6003' = 11, 'PMS7003' = 12, 'PPD42NS' = 13, 'SDS011' = 14, 'SPS30' = 15, 'SHT31' = 16, 'SHT30' = 17, 'SHT35' = 18, 'SEN5X' = 19, 'SCD30' = 20, 'NEXTPM' = 21, 'SHT10' = 22, 'SHT11' = 23, 'SHT15' = 24),
    location UInt32,
    lat Float32,
    lon Float32,
    timestamp DateTime,
    P1 Float32 COMMENT 'PM10, ug/m3',
    P2 Float32 COMMENT 'PM2.5, ug/m3',
    P0 Float32 COMMENT 'PM1, ug/m3',
    durP1 Float32,
    ratioP1 Float32,
    durP2 Float32,
    ratioP2 Float32,
    pressure Float32,
    altitude Float32,
    pressure_sealevel Float32,
    temperature Float32,
    humidity Float32,
    date Date MATERIALIZED toDate(timestamp)
)
ENGINE = MergeTree
ORDER BY (timestamp, sensor_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
