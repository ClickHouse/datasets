#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

################################################################################
# What must not be here
################################################################################

# The decisions this dataset is built on live in a loader, and loaders get edited, so they are
# asserted here as well, against the live schema. CDBS's party, app_party and ownership-interest
# tables name people and give their addresses, phones, e-mail, and in ownership_structure their
# gender, ethnicity and race; none of them may exist, and no column named for a street, a contact
# detail or a person may exist in any table.
assert_query "no party or ownership-interest table exists" "
    SELECT count() = 0 FROM system.tables
    WHERE database = '$DB' AND name LIKE 'fcc_broadcast%'
      AND match(name, '(party|ownership_structure|positional_int|ownership_other_int|ownership_interests|ownership_relationships|ownership_exemptions|ownership_contract|legal)')"
assert_query "no name, street address or contact column exists" "
    SELECT count() = 0 FROM system.columns
    WHERE database = '$DB' AND table LIKE 'fcc_broadcast%'
      AND (match(name, '(address|fac_zip|party_zip|contact_zip|phone|fax|email|e_mail|contact|lic_name|party_name|legal_name|sig_name|name_address|gender|ethnicity|race|citizenship)')
           OR name IN ('name', 'names', 'contract_person', 'title', 'ant_monitor_name'))"
# The licensee rule, re-applied to what was kept: every name in the table is one the rule keeps.
assert_query "every licensee name shown passes the organisation rule" "
    SELECT countIf(licensee != '' AND licensee != $(fcc_licensee_expr licensee)) = 0
    FROM \`$DB\`.fcc_broadcast_facilities"

################################################################################
# CDBS: frozen, so the counts are exact
################################################################################

# Sixteen tables, each in the ledger, each holding exactly what the ledger says was inserted and
# what the file had lines. CDBS will not change, so anything else is damage, not drift.
expected_tables="$(cdbs_all_tables | wc -l)"
assert_query "every CDBS table is in the ledger" "
    SELECT count() = $expected_tables FROM \`$DB\`.fcc_broadcast_cdbs_files FINAL"
for t in $(cdbs_all_tables); do
    table_exists "fcc_broadcast_cdbs_$t" || { monitor_fail "table fcc_broadcast_cdbs_$t does not exist"; continue; }
    assert_query "fcc_broadcast_cdbs_$t holds every record of $t.dat" "
        SELECT (SELECT count() FROM \`$DB\`.fcc_broadcast_cdbs_$t)
             = (SELECT rows_loaded FROM \`$DB\`.fcc_broadcast_cdbs_files FINAL WHERE table_name = '$t')
           AND (SELECT rows_loaded = records FROM \`$DB\`.fcc_broadcast_cdbs_files FINAL WHERE table_name = '$t')"
done
# The record counts of the 2024-01-10 bundle, from the files themselves. If the FCC ever
# republished the bundle these would move, and that is worth knowing.
assert_query "the CDBS row counts are those of the 2024-01-10 bundle" "
    SELECT groupArray((table_name, records)) = [('am_ant_sys', 91426), ('am_augs', 60567), ('am_eng_data', 39321),
        ('am_towers', 114574), ('ant_make', 112990), ('ant_pattern', 2180650), ('app_tracking', 981090),
        ('application', 1124480), ('call_sign_history', 147764), ('facility', 109812), ('fm_eng_data', 209371),
        ('frn_history', 139580), ('int_translator', 130097), ('ownership_group', 613623),
        ('ownership_report', 133026), ('tv_eng_data', 126641)]
    FROM (SELECT table_name, records FROM \`$DB\`.fcc_broadcast_cdbs_files FINAL ORDER BY table_name)"
assert_unique fcc_broadcast_cdbs_facility facility_id
assert_unique fcc_broadcast_cdbs_application application_id

# Shape: these catch a column that has shifted, not a fact that changed.
assert_query "CDBS services are the broadcast ones" "
    SELECT countIf(fac_service IN ('FM', 'AM', 'TV', 'DT', 'FX', 'TX', 'FB', 'LD', 'CA', 'DC', 'LP', 'TB', 'FS', 'DS', 'DD', 'DX', 'FL', 'TS')) / count() > 0.95
    FROM \`$DB\`.fcc_broadcast_cdbs_facility WHERE fac_service != ''"
assert_query "CDBS stops in January 2024" "
    SELECT max(last_change_date) BETWEEN '2023-09-01' AND '2024-01-31' FROM \`$DB\`.fcc_broadcast_cdbs_facility"
assert_query "FM frequencies are in the FM band" "
    SELECT countIf(fac_frequency BETWEEN 87.5 AND 108) / count() > 0.99
    FROM \`$DB\`.fcc_broadcast_cdbs_facility WHERE fac_service = 'FM' AND fac_frequency > 0"
assert_query "current FM transmitters are in or near the US" "
    SELECT countIf(latitude BETWEEN 13 AND 72 AND longitude BETWEEN -180 AND -60) / count() > 0.99
    FROM \`$DB\`.fcc_broadcast_cdbs_fm_eng_data WHERE eng_record_type = 'C' AND lat_deg > 0"
assert_query "every application's facility is a CDBS facility" "
    SELECT countIf(facility_id NOT IN (SELECT facility_id FROM \`$DB\`.fcc_broadcast_cdbs_facility)) / count() < 0.01
    FROM \`$DB\`.fcc_broadcast_cdbs_application"

################################################################################
# The live directory
################################################################################

assert_query "the directory holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.fcc_broadcast_facilities)
         = (SELECT rows_loaded FROM \`$DB\`.fcc_broadcast_facility_snapshots FINAL ORDER BY snapshot_date DESC LIMIT 1)"
assert_query "the last harvest asked for every listed station and got nearly all" "
    SELECT requested = listed_tv + listed_fm + listed_am AND fetched >= requested * 0.99
    FROM \`$DB\`.fcc_broadcast_facility_snapshots FINAL ORDER BY snapshot_date DESC LIMIT 1"
assert_query "the directory holds exactly one snapshot" "
    SELECT uniqExact(snapshot_date) = 1 FROM \`$DB\`.fcc_broadcast_facilities"
assert_unique fcc_broadcast_facilities "service, facility_id"

# Against the source's own count, now: the three getall lists, three requests, one line each.
counts="$(python3 -I -c '
import json, sys, urllib.request
ua = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
for s in ("tv", "fm", "am"):
    req = urllib.request.Request(sys.argv[1] + "/" + s + "/facility/getall", headers={"User-Agent": ua})
    doc = json.load(urllib.request.urlopen(req, timeout=60))
    print(s, len(doc["results"]["facilityList"]))' "$FCC_PF_URL" 2>/dev/null)" || counts=""
if [ "$(wc -l <<<"$counts")" = 3 ]; then
    # Within 3%: stations come and go in a week, a whole list of them does not.
    while read -r s n; do
        assert_query "the directory has as many $s stations as the FCC lists today ($n)" "
            SELECT abs(toInt64(count()) - $n) <= $n * 0.03 FROM \`$DB\`.fcc_broadcast_facilities WHERE service = '$s'"
    done <<<"$counts"
else
    monitor_fail "could not read the FCC's facility lists to compare against"
fi

assert_query "TV, FM and AM are all there" "
    SELECT countIf(service = 'tv') > 1500 AND countIf(service = 'fm') > 9000 AND countIf(service = 'am') > 3500
    FROM \`$DB\`.fcc_broadcast_facilities"
assert_query "most stations are licensed" "
    SELECT countIf(status LIKE 'LICENSED%') / count() > 0.9 FROM \`$DB\`.fcc_broadcast_facilities"
assert_query "licence expiry dates are plausible" "
    SELECT countIf(license_expiration_date BETWEEN '2015-01-01' AND today() + INTERVAL 9 YEAR) / countIf(license_expiration_date IS NOT NULL) > 0.99
    FROM \`$DB\`.fcc_broadcast_facilities"
# The rule withholds individuals' names; if it ever withheld most names it has broken.
assert_query "most licensee names are shown" "
    SELECT countIf(licensee != '') / count() > 0.7 FROM \`$DB\`.fcc_broadcast_facilities"
# The facility id is the one CDBS uses. New stations since January 2024 are not in CDBS, so this
# is a share, not all.
assert_query "most directory facilities are CDBS facilities" "
    SELECT countIf(facility_id IN (SELECT toUInt32(facility_id) FROM \`$DB\`.fcc_broadcast_cdbs_facility WHERE facility_id > 0)) / count() > 0.9
    FROM \`$DB\`.fcc_broadcast_facilities"

# Weekly. Two weeks without a harvest means the cron has stopped or the FCC is refusing us.
assert_fresh fcc_broadcast_facilities snapshot_date '15 DAY'
monitor_finish
