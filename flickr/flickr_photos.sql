-- Flickr photo metadata for every geotagged public photo the upstream crawl found: 217 million
-- rows, with coordinates, title, description, tags, license, view and favourite counts, and the
-- URL of each size Flickr renders.
--
-- The chain of custody matters here, because none of it is Flickr's own export. `bigdata-pw/Flickr`
-- on Hugging Face is a crawl of the Flickr API covering about 5.15 billion photos;
-- `do-me/Flickr-Geo` is that filtered to the 217,646,487 rows with a usable lat/lon pair, under
-- the Open Data Commons Attribution License; and this is that, projected to Web Mercator and
-- sorted on a Morton curve by the pipeline behind adsb.exposed. 217,502,206 rows survive here.
--
-- `mercator_x`/`mercator_y` follow the source's formula exactly, without the clamp to the
-- projection limit that the other geo tables in this collection use. 951 photos are tagged beyond
-- 85.0511 degrees of latitude, where Web Mercator has no finite answer; keeping the formula
-- identical keeps our sort key identical to the source's, which is what makes the import
-- verifiable slice by slice. Those 951 rows land at the edge of the map rather than nowhere.
--
-- `license` is Flickr's numeric code: 0 all rights reserved, 1-6 the Creative Commons variants,
-- 7 no known copyright restrictions, 8 United States government work, 9-10 public domain. The
-- metadata is ODC-BY; the photographs themselves are under whatever that column says.
ATTACH TABLE datasets.flickr_photos UUID '42e57e7f-1f2a-571f-8bb4-89681d31569c'
(
    mercator_x UInt32 MATERIALIZED 4294967295 * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 4294967295 * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    id String,
    owner String,
    url_sq String,
    width_sq UInt32,
    height_sq UInt32,
    url_q String,
    width_q UInt32,
    height_q UInt32,
    url_t String,
    width_t UInt32,
    height_t UInt32,
    url_s String,
    width_s UInt32,
    height_s UInt32,
    url_n String,
    width_n UInt32,
    height_n UInt32,
    url_w String,
    width_w UInt32,
    height_w UInt32,
    url_m String,
    width_m UInt32,
    height_m UInt32,
    url_z String,
    width_z UInt32,
    height_z UInt32,
    url_c String,
    width_c UInt32,
    height_c UInt32,
    url_l String,
    width_l UInt32,
    height_l UInt32,
    url_h String,
    width_h UInt32,
    height_h UInt32,
    url_k String,
    width_k UInt32,
    height_k UInt32,
    url_3k String,
    width_3k UInt32,
    height_3k UInt32,
    url_4k String,
    width_4k UInt32,
    height_4k UInt32,
    url_5k String,
    width_5k UInt32,
    height_5k UInt32,
    url_6k String,
    width_6k UInt32,
    height_6k UInt32,
    url_o String,
    width_o UInt32,
    height_o UInt32,
    title String,
    description String,
    tags Array(String),
    lat Float32,
    lon Float32,
    accuracy UInt16,
    place_id String,
    datetaken DateTime,
    count_views UInt32,
    count_faves UInt32,
    count_comments UInt32,
    license UInt8,
    rotation UInt16,
    originalformat LowCardinality(String),
    content_type UInt8,
    media LowCardinality(String),
    machine_tags Map(LowCardinality(String), String),
    sizes Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
