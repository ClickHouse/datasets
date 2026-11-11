#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows commons_files 140000000
assert_min_rows commons_pages 180000000
assert_min_rows commons_categories 900000000
assert_min_rows commons_usage 500000000
assert_min_rows commons_geotags 40000000
assert_min_rows commons_statements 1000000000
assert_min_rows commons_captions 5000000

# Two sources on two cadences, so two dumps - but within a source every table must agree.
# Pinned to the newest dump, not to a time window; the ledger accumulates across months.
assert_query "the MediaWiki tables all come from one dump" "
    SELECT count() = 5 FROM \`$DB\`.commons_dumps FINAL WHERE source = 'commonswiki'
      AND dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.commons_dumps FINAL
                  WHERE source = 'commonswiki')"
assert_query "the ledger counted what the tables hold" "
    SELECT countIf(rows != actual) = 0 FROM (
        SELECT s.rows AS rows, t.total_rows AS actual
        FROM (SELECT table, argMax(rows, loaded_at) AS rows FROM \`$DB\`.commons_dumps FINAL
              GROUP BY table) AS s
        INNER JOIN (SELECT name, total_rows FROM system.tables WHERE database = '$DB') AS t
        ON s.table = t.name)"
assert_fresh commons_dumps generated '70 DAY'

# The page table is the hub: every other table's page_id has to resolve, or the joins that
# this dataset exists for silently return nothing.
assert_query "file page ids resolve to a File page" "
    SELECT countIf(p.namespace != 6) / count() < 0.001 FROM (
        SELECT page_id FROM \`$DB\`.commons_files WHERE page_id > 0 LIMIT 50000) AS f
    LEFT JOIN \`$DB\`.commons_pages AS p ON f.page_id = p.page_id"
assert_query "nearly every file has a page" "
    SELECT countIf(page_id = 0) / count() < 0.001 FROM \`$DB\`.commons_files"
assert_query "geotag page ids resolve" "
    SELECT countIf(p.title = '') / count() < 0.01 FROM (
        SELECT page_id FROM \`$DB\`.commons_geotags LIMIT 50000) AS g
    LEFT JOIN \`$DB\`.commons_pages AS p ON g.page_id = p.page_id"
assert_query "most pages are files" "
    SELECT countIf(namespace = 6) / count() > 0.7 FROM \`$DB\`.commons_pages"

# The image table itself.
assert_query "images have dimensions and a type" "
    SELECT countIf(width = 0) / count() < 0.15 AND countIf(media_type = '') / count() < 0.01
    FROM \`$DB\`.commons_files WHERE major_mime = 'image'"
assert_query "JPEG is the commonest format" "
    SELECT argMax(minor_mime, n) = 'jpeg' FROM (
        SELECT minor_mime, count() AS n FROM \`$DB\`.commons_files GROUP BY minor_mime)"
# 2002, not 2004: Commons opened in September 2004, but a file imported from a Wikipedia
# keeps its original upload date and twenty-five of them predate Commons itself.
assert_query "upload dates are plausible" "
    SELECT min(uploaded) > '2002-01-01' AND max(uploaded) <= now() + INTERVAL 1 DAY
    FROM \`$DB\`.commons_files WHERE uploaded > '1971-01-01'"
assert_query "sha1 is the 31-character base-36 MediaWiki form" "
    SELECT countIf(length(sha1) NOT IN (0, 31)) / count() < 0.001 FROM \`$DB\`.commons_files"

# EXIF. This is the unusual half of the dataset and the part a schema change would empty.
assert_query "millions of files carry a camera make" "
    SELECT countIf(camera_make != '') > 15000000 FROM \`$DB\`.commons_files"
# The raw EXIF has to survive beside the columns extracted from it. It did not on the first
# load: the extract named the column `exif_json`, the table calls it `exif`, and Native matches
# by name - so 148 million blobs were dropped in silence and every camera column was still right.
assert_query "the raw EXIF is there, not only the columns from it" "
    SELECT countIf(camera_make != '' AND exif = '') = 0 FROM \`$DB\`.commons_files"
assert_query "Canon, Nikon, Apple and Sony are all in there" "
    SELECT count() = 4 FROM (
        SELECT camera_make FROM \`$DB\`.commons_files
        WHERE camera_make IN ('Canon', 'NIKON CORPORATION', 'Apple', 'SONY')
        GROUP BY camera_make)"
# A fraction rather than zero: 4294967295 is EXIF's "unknown" sentinel and a few cameras write
# it into FNumber, so `4294967295/100` divides out to 42,949,672. That is the source being
# wrong, not the parse; what would mean a broken parse is a large share, or values that look
# like unreduced rationals.
assert_query "exposure settings decoded to numbers, not to rationals" "
    SELECT countIf(f_number NOT BETWEEN 0.5 AND 100) / count() < 0.01
       AND countIf(focal_length NOT BETWEEN 0 AND 5000) / count() < 0.01
       AND countIf(f_number BETWEEN 1 AND 32) / count() > 0.8
    FROM \`$DB\`.commons_files WHERE camera_make != '' AND f_number IS NOT NULL"
assert_query "most files with a camera have an exposure time" "
    SELECT countIf(exposure_time IS NULL) / count() < 0.2
    FROM \`$DB\`.commons_files WHERE camera_make != ''"

# Categories: the name has to have been resolved out of linktarget, not left as an id.
# Not "no numeric names" - Category:1871 is a real and well-populated Commons category. What
# would mean the linktarget join failed is empty names, or names that are *all* numeric.
assert_query "category names are names" "
    SELECT countIf(category = '') = 0
       AND countIf(match(category, '^[0-9]+\$')) / count() < 0.001
    FROM \`$DB\`.commons_categories"
assert_query "the category types are the three MediaWiki defines" "
    SELECT uniqExact(type) <= 3 AND countIf(type = 'file') > 500000000
    FROM \`$DB\`.commons_categories"

# Usage and geotags.
assert_query "enwiki uses the most Commons files" "
    SELECT argMax(wiki, n) = 'enwiki' FROM (
        SELECT wiki, count() AS n FROM \`$DB\`.commons_usage GROUP BY wiki)"
assert_query "coordinates are on the globe" "
    SELECT countIf(latitude NOT BETWEEN -90 AND 90 OR longitude NOT BETWEEN -180 AND 180) = 0
    FROM \`$DB\`.commons_geotags"

# Structured data.
assert_query "depicts statements exist in quantity" "
    SELECT count() > 10000000 FROM \`$DB\`.commons_statements WHERE property = 'P180'"
assert_query "structured data page ids resolve to Commons pages" "
    SELECT countIf(p.page_id = 0) / count() < 0.02 FROM (
        SELECT page_id FROM \`$DB\`.commons_statements WHERE property = 'P180' LIMIT 20000) AS s
    LEFT JOIN \`$DB\`.commons_pages AS p ON s.page_id = p.page_id"
assert_query "entity-valued statements decoded to Q-ids" "
    SELECT countIf(NOT match(value, '^[QPL][0-9]+\$')) = 0
    FROM \`$DB\`.commons_statements WHERE value_type = 'wikibase-entityid' AND snaktype = 'value'"

monitor_finish
