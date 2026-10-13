-- The GDELT 2.0 Global Knowledge Graph: one row per news article, from February 2015.
--
-- Where gdelt_events says "this happened", the GKG says what the article was *about* - every
-- theme, person, organisation, location and quotation it mentions, its emotional profile across
-- 2,300 measures, and the images and videos embedded in it. It is by far the largest part of
-- GDELT: 2.88 TB compressed against 40 GB for events.
--
-- Most columns are GDELT's own packed encodings rather than arrays, and they are kept verbatim.
-- A theme list is `THEME,offset;THEME,offset;...`, GCAM is `wc:123,c1.1:4,v11.1:0.3,...`. Parsing
-- them into arrays here would mean choosing one of several reasonable splits and baking it in;
-- splitByChar at query time costs little and keeps the original addressable. `queries/` shows the
-- idiom for each.
ATTACH TABLE datasets.gdelt_gkg UUID 'be42f880-9a5b-5221-8c01-a09ef72a4a1a'
(
    gkg_record_id String,                     -- YYYYMMDDHHMMSS-N, unique per record
    date DateTime,
    source_collection_identifier UInt8,       -- 1 web, 2 citation-only, 3 core RSS, ...
    source_common_name String,                -- the outlet's domain
    document_identifier String,               -- the article URL
    v1_counts String,                         -- counted things: KILL#47#..., packed
    v21_counts String,                        -- the same with character offsets
    v1_themes String,                         -- GDELT theme codes, semicolon separated
    v2_enhanced_themes String,                -- themes with character offsets
    v1_locations String,
    v2_enhanced_locations String,
    v1_persons String,
    v2_enhanced_persons String,
    v1_organizations String,
    v2_enhanced_organizations String,
    v15_tone String,                          -- tone,positive,negative,polarity,activity,self-ref,wordcount
    v21_enhanced_dates String,
    -- The Global Content Analysis Measures: ~2,300 emotional and thematic dimensions per article,
    -- packed as key:value pairs. The single largest column in GDELT.
    v2_gcam String,
    v21_sharing_image String,
    v21_related_images String,
    v21_social_image_embeds String,
    v21_social_video_embeds String,
    v21_quotations String,                    -- quotes with offsets and speakers
    v21_all_names String,
    v21_amounts String,                       -- quantities with their units and objects
    v21_translation_info String,
    v2_extras_xml String,
    retrieved_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (date, gkg_record_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
