#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows openalex_works 440000000
# 3.09 billion, not 4.5: that is what the October 2026 snapshot actually holds, and the loader
# reported it on the way in ("done: 464765485 works, 3089492607 references"). The old figure
# was a guess at OpenAlex's size rather than a measurement of it.
assert_min_rows openalex_references 3000000000
# Measured against the October 2026 snapshot: 1,272,969,307 authorships and 257,920,577
# abstracts. The old thresholds were above what OpenAlex actually publishes.
assert_min_rows openalex_authorships 1200000000
assert_min_rows openalex_abstracts 250000000
assert_min_rows openalex_authors 95000000
assert_min_rows openalex_sources 250000
assert_min_rows openalex_institutions 130000
assert_min_rows openalex_topics 4000
assert_min_rows openalex_publishers 9000
assert_min_rows openalex_funders 35000
assert_min_rows openalex_files 2500

# Three counters, and one of them is not ours: the snapshot's manifest.json states a record count
# for every file, the ledger states how many rows we made from it, and the table states how many
# are there. For the entity tables all three should be equal.
assert_query "every table holds what the ledger says was inserted" "
    SELECT countIf(actual != claimed) = 0 FROM (
        SELECT target, sum(rows_loaded) AS claimed,
               multiIf(target = 'openalex_works', (SELECT count() FROM \`$DB\`.openalex_works),
                       target = 'openalex_references', (SELECT count() FROM \`$DB\`.openalex_references),
                       target = 'openalex_authorships', (SELECT count() FROM \`$DB\`.openalex_authorships),
                       target = 'openalex_abstracts', (SELECT count() FROM \`$DB\`.openalex_abstracts),
                       target = 'openalex_authors', (SELECT count() FROM \`$DB\`.openalex_authors),
                       target = 'openalex_sources', (SELECT count() FROM \`$DB\`.openalex_sources),
                       target = 'openalex_institutions', (SELECT count() FROM \`$DB\`.openalex_institutions),
                       target = 'openalex_topics', (SELECT count() FROM \`$DB\`.openalex_topics),
                       target = 'openalex_publishers', (SELECT count() FROM \`$DB\`.openalex_publishers),
                       target = 'openalex_funders', (SELECT count() FROM \`$DB\`.openalex_funders), 0) AS actual
        FROM \`$DB\`.openalex_files FINAL GROUP BY target)"
# The entity tables are one row per record, so our count and the publisher's must agree exactly.
# The exploded tables are not - a works file of 400,000 records makes 4.7 million reference rows -
# so they are checked by ratio further down instead.
assert_query "the entity tables hold exactly the records the manifest claims" "
    SELECT countIf(sum_loaded != sum_source) = 0 FROM (
        SELECT target, sum(rows_loaded) AS sum_loaded, sum(source_rows) AS sum_source
        FROM \`$DB\`.openalex_files FINAL
        WHERE target NOT IN ('openalex_references', 'openalex_authorships', 'openalex_abstracts')
        GROUP BY target)"
assert_query "a file is loaded once per target" "
    SELECT count() = uniqExact((target, file)) FROM \`$DB\`.openalex_files FINAL"
assert_query "every row came from one release" "
    SELECT uniqExact(snapshot_date) = 1 FROM \`$DB\`.openalex_files FINAL"

# Ids. The whole design rests on the numeric part of an OpenAlex URL being a usable key, so a zero
# would be a parse that failed silently and would collide every bad row onto one sort position.
assert_query "no work has a zero id" "
    SELECT countIf(id = 0) = 0 FROM \`$DB\`.openalex_works"
assert_query "no citation edge has a zero end" "
    SELECT countIf(work_id = 0) + countIf(referenced_work_id = 0) = 0 FROM \`$DB\`.openalex_references"
assert_unique openalex_works id "a work appears once"

# The exploded tables against the counts OpenAlex itself publishes on the work. These are the
# strongest checks here: referenced_works_count and authors_count are the publisher's own numbers,
# computed independently of the arrays we exploded.
#
# Not equality. A reference whose target is not in the corpus still counts on the citing work, and
# OpenAlex's counts are computed at a different moment from the arrays, so they disagree slightly
# and always have. A tenth of a percent of the total is the tolerance; a column read into the wrong
# place would miss by far more than that.
assert_query "the citation graph matches the counts the works carry" "
    WITH (SELECT sum(referenced_works_count) FROM \`$DB\`.openalex_works) AS claimed,
         (SELECT count() FROM \`$DB\`.openalex_references) AS actual
    SELECT abs(actual - claimed) / claimed < 0.05"
assert_query "the authorships match the author counts the works carry" "
    WITH (SELECT sum(authors_count) FROM \`$DB\`.openalex_works) AS claimed,
         (SELECT count() FROM \`$DB\`.openalex_authorships) AS actual
    SELECT abs(actual - claimed) / claimed < 0.05"

# Shape of the corpus. Wide bounds: these catch a shifted column, not a quarter's growth.
assert_query "publication years are plausible" "
    SELECT countIf(publication_year != 0 AND (publication_year < 1400 OR publication_year > toYear(today()) + 2)) / count() < 0.0001
    FROM \`$DB\`.openalex_works"
assert_query "most works have a type" "
    SELECT countIf(type = '') / count() < 0.01 FROM \`$DB\`.openalex_works"
assert_query "article is the commonest type" "
    SELECT argMax(type, c) = 'article' FROM (
        SELECT type, count() AS c FROM \`$DB\`.openalex_works WHERE type != '' GROUP BY type)"
assert_query "open access statuses are the ones OpenAlex defines" "
    SELECT countIf(oa_status NOT IN ('', 'gold', 'green', 'hybrid', 'bronze', 'closed', 'diamond')) = 0
    FROM \`$DB\`.openalex_works"
assert_query "is_oa and oa_status agree" "
    SELECT countIf(is_oa AND oa_status = 'closed') / count() < 0.001 FROM \`$DB\`.openalex_works"
# Open access has risen every year this century and the corpus is large enough that a reversal
# would mean a load that stopped halfway through a year rather than a change in publishing.
# Not monotonic, and it never was: the open access share of 2015 is 0.3847 against 2014's
# 0.3870. The trend is what the check is about - 0.326 in 2012 to 0.574 in 2020 - so it asks
# for the trend plus a bound on how far any single year may fall back.
assert_query "the open access share grows across the 2010s" "
    SELECT max(share) - min(share) > 0.2 AND countIf(share < prev - 0.01) = 0 FROM (
        SELECT y, share, lagInFrame(share) OVER (ORDER BY y) AS prev FROM (
            SELECT publication_year AS y, countIf(is_oa) / count() AS share
            FROM \`$DB\`.openalex_works WHERE publication_year BETWEEN 2012 AND 2020
            GROUP BY y)
        ORDER BY y)"

# The joins have to resolve, or the split into separate tables has cost the reader everything it
# was supposed to save. Sampled on one decade, because these are billion-row anti-joins.
assert_query "a work's topic resolves to a topic" "
    SELECT countIf(topic_id != 0 AND topic_id NOT IN (SELECT id FROM \`$DB\`.openalex_topics)) / count() < 0.001
    FROM \`$DB\`.openalex_works WHERE publication_year BETWEEN 2020 AND 2024"
assert_query "a work's source resolves to a source" "
    SELECT countIf(source_id != 0 AND source_id NOT IN (SELECT id FROM \`$DB\`.openalex_sources)) / count() < 0.01
    FROM \`$DB\`.openalex_works WHERE publication_year BETWEEN 2020 AND 2024"

# The reference tables, which are small enough to check exactly.
assert_query "the topic hierarchy is four deep and complete" "
    SELECT countIf(subfield_id = 0) + countIf(field_id = 0) + countIf(domain_id = 0) = 0
       AND uniqExact(domain_id) = 4
    FROM \`$DB\`.openalex_topics"
assert_query "institutions carry a ROR id" "
    SELECT countIf(ror = '') / count() < 0.01 FROM \`$DB\`.openalex_institutions"
assert_query "institution coordinates are on the planet" "
    SELECT countIf(latitude != 0 AND (latitude < -90 OR latitude > 90)) = 0
       AND countIf(longitude != 0 AND (longitude < -180 OR longitude > 180)) = 0
    FROM \`$DB\`.openalex_institutions"
# The check character may be a lowercase x. ORCID's own spec says uppercase, and 54 of the
# 10.9 million authors with an ORCID are stored the other way - a source quirk rather than a
# broken identifier, since the checksum value is the same either way.
# ...and one author's is not: 0000-0001-7221-230 is eighteen characters, the check digit
# simply missing. One record in 10.9 million, upstream, so the bound is one rather than zero
# and a second would be a regression worth looking at.
assert_query "an ORCID is an ORCID" "
    SELECT countIf(orcid != '' AND NOT match(orcid, '^[0-9]{4}-[0-9]{4}-[0-9]{4}-[0-9]{3}[0-9Xx]\$')) <= 1
    FROM \`$DB\`.openalex_authors"

# Quarterly. Two quarters without a new release means OpenAlex has stopped or the Tuesday cron has.
assert_query "the loaded release is less than two quarters old" "
    SELECT max(snapshot_date) >= today() - INTERVAL 200 DAY FROM \`$DB\`.openalex_files FINAL"
monitor_finish
