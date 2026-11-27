-- Every fuel price reported by every filling station in France since 2007: 64.6 million records.
--
-- Since 2007 French law (arrêté of 12 December 2006) has obliged every station selling more than
-- 500 m³ a year to report each change of a pump price to the government, which publishes them
-- on prix-carburants.gouv.fr. This is the full archive: one row per report, as the station sent it.
--
--     SELECT toStartOfMonth(time) AS month, round(avg(price), 3) AS eur_per_litre
--     FROM datasets.fr_fuel_prices WHERE fuel = 'Gazole' GROUP BY month ORDER BY month
--
-- A row is a report, not necessarily a change: stations re-send an unchanged price, which made
-- 22% of rows in 2007 and about half of them since 2015 a repeat of the row before. Use the
-- latest row at or before a moment to know the price then; count rows only to count reports.
--
-- `price` is euros per litre. The source changed unit at the start of 2022 - thousandths of a
-- euro (1304) in the files for 2007-2021, euros (1.304) from 2022 - and this column has
-- been converted to euros for every year. Stations sometimes key in nonsense (0.001, 9.999):
-- 1,554 rows, 0.002%, fall outside 0.30-4 euros, and they are kept as reported.
--
-- `time` is the station's timestamp as published, read as French local time. 16,896 rows in the
-- 2015 and 2016 files are exact duplicates of another row; they are in the source and kept.
--
-- Ministère de l'Économie, prix-carburants.gouv.fr, Licence Ouverte / Open Licence 2.0.
ATTACH TABLE datasets.fr_fuel_prices UUID '4d747c52-c2ab-5bf4-8197-de4204b03205'
(
    fuel LowCardinality(String) COMMENT 'Gazole (diesel), SP95, SP98, E10, E85 or GPLc (LPG)',
    station_id UInt32 COMMENT 'The station (point de vente) id; joins fr_fuel_prices_stations',
    time DateTime('Europe/Paris') COMMENT 'When the station reported the price, French local time',
    price Decimal32(3) COMMENT 'Euros per litre, converted from thousandths of a euro for 2007-2021',
    fuel_id UInt8 COMMENT 'The source''s fuel code: 1 Gazole, 2 SP95, 3 E85, 4 GPLc, 5 E10, 6 SP98',
    year UInt16 COMMENT 'The yearly archive file the row came from'
)
ENGINE = MergeTree
ORDER BY (fuel, station_id, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
