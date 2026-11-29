#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Every source has an edition, and a recent one. Each publishes monthly; 45 days covers a source
# whose new edition is a little late, and catches a collector that has stopped or a discovery that
# no longer finds anything (a moved URL fails quietly - the run warns, nothing else does).
for s in uhc anthem aetna_alicsi aetna_alicfi aetna_asa cigna hcsc_illinois hcsc_texas hcsc_oklahoma hcsc_new_mexico hcsc_montana centene; do
    assert_query "$s has an edition from the last 45 days" "
        SELECT max(edition) >= today() - 45 FROM \`$DB\`.payer_prices_indexes WHERE source = '$s'"
done

# The ledger is written last and only when the rows are all there; each edition's rows have to
# match what the ledger says the documents held.
assert_query "every edition's file references match its ledger" "
    SELECT count() = 0 FROM (
        SELECT source, edition, sum(rows) AS want
        FROM \`$DB\`.payer_prices_indexes GROUP BY source, edition) AS l
    LEFT JOIN (
        SELECT source, edition, count() AS got
        FROM \`$DB\`.payer_prices_toc GROUP BY source, edition) AS t USING (source, edition)
    WHERE want != got"
assert_query "no rows belong to an edition the ledger does not have" "
    SELECT count() = 0 FROM \`$DB\`.payer_prices_toc
    WHERE (source, edition) NOT IN (SELECT source, edition FROM \`$DB\`.payer_prices_indexes)"

# Sizes of the latest editions, against what was measured on 2026-11-27: UnitedHealthcare listed
# 68,757 index documents and 7,547 in-network files of 96.6 TB; Aetna's ALICSI brand ~11,800 files.
# A fraction of that is a listing that changed shape, not an insurer that shrank.
assert_query "UnitedHealthcare's latest edition has at least 50,000 index documents" "
    SELECT count() >= 50000 FROM \`$DB\`.payer_prices_indexes
    WHERE source = 'uhc' AND edition = (SELECT max(edition) FROM \`$DB\`.payer_prices_indexes WHERE source = 'uhc')"
assert_query "UnitedHealthcare's latest edition lists over 50 TB of in-network files" "
    SELECT sum(bytes) > 50e12 FROM \`$DB\`.payer_prices_files
    WHERE source = 'uhc' AND file_type = 'in_network'
      AND edition = (SELECT max(edition) FROM \`$DB\`.payer_prices_files WHERE source = 'uhc')"
assert_query "few index documents failed to parse" "
    SELECT countIf(error != '') / count() < 0.01 FROM \`$DB\`.payer_prices_indexes"
# A file's size comes from the listing or a HEAD; HEADs that fail leave it NULL. Signed links that
# expired would show here as a sudden jump.
assert_query "most files have a size" "
    SELECT countIf(bytes IS NULL) / count() < 0.05 FROM \`$DB\`.payer_prices_files
    WHERE edition >= today() - 45"
assert_query "plans have an id" "
    SELECT countIf(plan_id = '') / count() < 0.05 FROM \`$DB\`.payer_prices_plans WHERE edition >= today() - 45"

# Phase 2, the rate files. The ledger row is written only after the rows are counted, so a file
# whose rows disagree with its ledger is one loaded twice, or deleted half way.
assert_query "every rate file's price count matches its rows" "
    SELECT count() = 0 FROM (
        SELECT f.file_id, f.prices, r.n
        FROM \`$DB\`.payer_prices_rate_files AS f
        LEFT JOIN (SELECT file_id, count() AS n FROM \`$DB\`.payer_prices_rates GROUP BY file_id) AS r USING file_id
        WHERE f.prices != r.n)"
assert_query "no rates belong to a file the ledger does not have" "
    SELECT count() = 0 FROM \`$DB\`.payer_prices_rates
    WHERE file_id NOT IN (SELECT file_id FROM \`$DB\`.payer_prices_rate_files)"
# Every in-network file of the latest edition of the sources loaded by default is loaded, a few
# days after the edition appears: Centene's 33 files take a minute, Cigna's 121 about an hour.
for s in centene cigna; do
    assert_query "$s: every in-network file of an edition older than 3 days is loaded" "
        WITH (SELECT max(edition) FROM \`$DB\`.payer_prices_indexes WHERE source = '$s') AS e
        SELECT e > today() - 3 OR (
            SELECT count() FROM \`$DB\`.payer_prices_files WHERE source = '$s' AND edition = e AND file_type = 'in_network')
          = (SELECT count() FROM \`$DB\`.payer_prices_rate_files WHERE source = '$s' AND edition = e)"
done
assert_query "few rate files failed to parse" "
    SELECT countIf(error != '') / greatest(count(), 1) < 0.02 FROM \`$DB\`.payer_prices_rate_files"

monitor_finish
