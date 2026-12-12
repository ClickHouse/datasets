-- Every night of every Airbnb listing Inside Airbnb has collected: one row per listing, per night,
-- per snapshot.
--
-- Each snapshot records the next 365 nights of every listing's calendar as it stood that day -
-- whether the night was bookable and, until mid-2025, what it cost. So the same night appears once in
-- each snapshot that could see it, and comparing snapshots shows a price being changed or a night
-- being booked:
--
--     SELECT snapshot_date, date, available, price
--     FROM datasets.inside_airbnb_calendar
--     WHERE area = 'switzerland/vd/vaud' AND listing_id = 14793111 ORDER BY date, snapshot_date
--
-- **Nightly prices stop in mid-2025.** Vaud, collected monthly, has `price` on every night up to
-- 2025-05-02 and on none from 2025-07-04; later files leave the column empty or drop it, and the
-- loader stores NULL. (Nov-Dec 2023 is a two-month hole of the same kind; early snapshots such as
-- 2017 price only the nights that were still available.) For a recent price, use `price` in
-- inside_airbnb_listings, which is still collected. `available = false` means the night was booked *or* blocked by the host - the source
-- does not distinguish them.
--
-- Prices are in the listing's local currency, whatever symbol the file writes (it always writes
-- `$`). `area` is the path the file came from on data.insideairbnb.com; `ireland` contains
-- `ireland/leinster/dublin`, so do not sum across both.
--
-- Inside Airbnb, http://insideairbnb.com, CC BY 4.0.
ATTACH TABLE datasets.inside_airbnb_calendar UUID '30419db4-aaf2-58f3-b29b-0f54a59e41fc'
(
    area LowCardinality(String) COMMENT 'Path on data.insideairbnb.com, e.g. united-states/ny/albany',
    country LowCardinality(String) COMMENT 'First path component (slug)',
    region LowCardinality(String) COMMENT 'Second path component, empty for a country-wide area',
    city LowCardinality(String) COMMENT 'Third path component, empty for a country-wide area',
    snapshot_date Date COMMENT 'The snapshot, from the path',
    listing_id UInt64,
    date Date COMMENT 'The night',
    available Bool COMMENT 'Bookable on the snapshot date; false is booked or blocked',
    price Nullable(Decimal(12, 2)) COMMENT 'Nightly price in local currency; NULL in calendars after Airbnb stopped exposing it',
    adjusted_price Nullable(Decimal(12, 2)) COMMENT 'Price after length-of-stay discounts, where given',
    minimum_nights Nullable(UInt32),
    maximum_nights Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (area, listing_id, date, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
