#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows gaia_source 10000000
assert_min_rows gaia_files 20
assert_query "coordinates are on the sphere" "
    SELECT min(ra) >= 0 AND max(ra) <= 360 AND min(dec) >= -90 AND max(dec) <= 90
    FROM \`$DB\`.gaia_source"
assert_query "galactic coordinates are too" "
    SELECT min(l) >= 0 AND max(l) <= 360 AND min(b) >= -90 AND max(b) <= 90
    FROM \`$DB\`.gaia_source"
# source_id's top bits are the HEALPix level 12 pixel, which is the whole reason the sort key works.
# If that ever stopped being true, ordering by source_id would stop being ordering by sky position.
assert_query "source_id still encodes the sky position" "
    SELECT count() = 0 FROM \`$DB\`.gaia_source
    WHERE intDiv(source_id, 8796093022208) NOT BETWEEN 0 AND 786431"
assert_query "every star is in a file we recorded" "
    SELECT count() = 0 FROM \`$DB\`.gaia_source
    WHERE intDiv(source_id, 8796093022208) NOT IN (
        SELECT arrayJoin(range(healpix8_min, healpix8_max + 1)) FROM \`$DB\`.gaia_files FINAL)"
assert_query "the ledger agrees with the table" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.gaia_files FINAL) = (SELECT count() FROM \`$DB\`.gaia_source)"
# A missing parallax is null, never zero: zero would place the star at infinite distance, and a
# meaningful fraction of Gaia sources genuinely have no distance measurement at all.
assert_query "parallax is missing rather than zero" "
    SELECT countIf(parallax = 0) = 0 FROM \`$DB\`.gaia_source"
assert_query "some sources have no parallax, as expected" "
    SELECT countIf(parallax IS NULL) / count() BETWEEN 0.001 AND 0.5 FROM \`$DB\`.gaia_source"
assert_query "magnitudes are magnitudes" "
    SELECT min(phot_g_mean_mag) > 1 AND max(phot_g_mean_mag) < 25 FROM \`$DB\`.gaia_source"
assert_query "the brightest stars are where the plane is" "
    SELECT avg(abs(b)) < 40 FROM \`$DB\`.gaia_source WHERE phot_g_mean_mag < 12"

# ---- Gaia DR4: the dr4_* tables, loaded by gaia/dr4 ----
table_exists dr4_files || monitor_fail "table dr4_files does not exist"
# The reconciliation every loader here needs (see gaia/dr4/lib.sh): what the ledger says went into
# each table against what the table holds. The two are measured independently - the ledger's rows
# come from the Parquet footers, total_rows from the parts. A table with an insert in flight is
# skipped, because its parts are ahead of its ledger by design until the insert is checked.
assert_query "every DR4 table holds exactly what its ledger says" "
    SELECT count() = 0 FROM (
        SELECT l.table AS t, l.s AS ledger, ifNull(p.total_rows, 0) AS held
        FROM (SELECT table, sum(rows) AS s FROM \`$DB\`.dr4_files FINAL GROUP BY table) AS l
        FULL OUTER JOIN (SELECT name AS table, total_rows FROM system.tables
                         WHERE database = '$DB' AND name LIKE 'dr4\\_%' AND name != 'dr4_files'
                           AND total_rows > 0) AS p USING (table)
        WHERE ledger != held
          AND t NOT IN (SELECT extract(query_id, '^gaia-dr4-(dr4_[a-z0-9_]+)-[0-9a-f]{12}-')
                        FROM system.processes WHERE query_id LIKE 'gaia-dr4-%'))"
# No table can hold more files or rows than ESA published, whatever state the load is in.
products_values="$(grep -v '^#' "$DATASET_DIR/dr4/products.tsv" | awk -F'\t' '{printf "%s(%s, %d, %d)", (NR > 1 ? ", " : ""), "\x27" $1 "\x27", $3, $5}')"
assert_query "no DR4 table has more files or rows than ESA published" "
    SELECT count() = 0 FROM (SELECT table, count() AS f, sum(rows) AS r FROM \`$DB\`.dr4_files FINAL GROUP BY table) AS l
    LEFT JOIN (SELECT * FROM VALUES('table String, files UInt64, rows UInt64', $products_values)) AS p USING (table)
    WHERE p.table = '' OR l.f > p.files OR l.r > p.rows"
assert_query "a DR4 file that is fully loaded holds the rows its footer promised" "
    SELECT count() = 0 FROM (SELECT table, count() AS f, sum(rows) AS r FROM \`$DB\`.dr4_files FINAL GROUP BY table) AS l
    JOIN (SELECT * FROM VALUES('table String, files UInt64, rows UInt64', $products_values)) AS p USING (table)
    WHERE l.f = p.files AND l.r != p.rows"
# The same physical facts as DR3's gaia_source, once DR4's has stars in it.
assert_query "DR4 coordinates are on the sphere" "
    SELECT count() = 0 OR (min(ra) >= 0 AND max(ra) <= 360 AND min(dec) >= -90 AND max(dec) <= 90)
    FROM \`$DB\`.dr4_gaia_source"
assert_query "DR4 source_id still encodes the sky position" "
    SELECT count() = 0 FROM \`$DB\`.dr4_gaia_source
    WHERE intDiv(source_id, 8796093022208) NOT BETWEEN 0 AND 786431"
# Unlike DR3, DR4 does publish a few parallaxes of exactly zero - six in the first 46.6 million
# sources, all from the gaia_source_environment module, each with a real error (0.4 to 3 mas) and
# present as 0 in ESA's own Parquet. So the check is for what a null turned into a zero would look
# like instead: millions of them (15% of sources have no parallax), and no error beside them.
assert_query "DR4 parallax is missing rather than zero" "
    SELECT countIf(parallax = 0) < count() / 100000 AND countIf(parallax = 0 AND parallax_error IS NULL) = 0
    FROM \`$DB\`.dr4_gaia_source"
monitor_finish
