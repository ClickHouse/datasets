#!/usr/bin/env bash
# runner: inline
# timeout: 2h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/tables.sh"

D="\`$DB\`"
FILES="(SELECT endpoint, records, export_date, file FROM $D.openfda_files WHERE (endpoint, loaded_at) IN (SELECT endpoint, max(loaded_at) FROM $D.openfda_files GROUP BY endpoint))"

# Every table against the manifest its load was checked with.
for t in $(printf '%s\n' "${OPENFDA_TABLES[@]}" | cut -d' ' -f1 | sort -u); do
    endpoints=""
    for e in "${!OPENFDA_TABLES[@]}"; do [[ "${OPENFDA_TABLES[$e]} " != "$t "* ]] || endpoints+="${endpoints:+, }'$e'"; done
    count="count()"
    case "$t" in
        openfda_covid_omics) count="uniqExact(sample_id)" ;;
        openfda_tobacco_research) count="uniqExact(study, record)" ;;
    esac
    assert_query "$t has every record of the export" "
        SELECT (SELECT $count FROM $D.$t) = (SELECT sum(records) FROM $FILES WHERE endpoint IN ($endpoints))"
done
assert_query "all 31 endpoints are loaded, none twice in one load" "
    SELECT uniqExact(endpoint) = 31 AND count() = uniqExact(endpoint, file) FROM $FILES"
# The source refreshes most endpoints weekly, and an export older than two months means it or we stopped.
assert_query "drug and device events were exported in the last 75 days" "
    SELECT min(export_date) > today() - 75 FROM $FILES WHERE endpoint IN ('drug/event', 'device/event')"

# FDA itself has some 1,800 reports of 2004 to 2012, those with the old kind of number, in two of its releases.
assert_query "one row per drug event report, except old ones that FDA released twice" "
    SELECT count() < 3000 AND countIf(id NOT LIKE '%-%' OR n != 2 OR releases != 2) = 0
    FROM (SELECT safety_report_id AS id, count() AS n, uniqExact(transmission_date) AS releases
          FROM $D.openfda_drug_events GROUP BY id HAVING n > 1)"
assert_unique openfda_device_events mdr_report_key "one row per device event report"
assert_unique openfda_drug_products id "one row per product block"
assert_unique openfda_drug_labels set_id "one row per drug label"
assert_unique openfda_device_udi public_device_record_key "one row per device record"
assert_unique openfda_device_510k k_number "one row per premarket notification"

assert_query "every drug and reaction belongs to a report" "
    SELECT (SELECT count() FROM $D.openfda_drug_event_drugs WHERE safety_report_id NOT IN (SELECT safety_report_id FROM $D.openfda_drug_events))
         + (SELECT count() FROM $D.openfda_drug_event_reactions WHERE safety_report_id NOT IN (SELECT safety_report_id FROM $D.openfda_drug_events)) = 0"
assert_query "every matched drug has its product" "
    SELECT countIf(openfda_id != 0 AND openfda_id NOT IN (SELECT id FROM $D.openfda_drug_products)) = 0 FROM $D.openfda_drug_event_drugs"
assert_query "every device, patient and narrative belongs to a report" "
    SELECT (SELECT count() FROM $D.openfda_device_event_devices WHERE mdr_report_key NOT IN (SELECT mdr_report_key FROM $D.openfda_device_events))
         + (SELECT count() FROM $D.openfda_device_event_patients WHERE mdr_report_key NOT IN (SELECT mdr_report_key FROM $D.openfda_device_events))
         + (SELECT count() FROM $D.openfda_device_event_texts WHERE mdr_report_key NOT IN (SELECT mdr_report_key FROM $D.openfda_device_events)) = 0"
assert_query "every section belongs to a label" "
    SELECT count() = 0 FROM $D.openfda_drug_label_sections WHERE set_id NOT IN (SELECT set_id FROM $D.openfda_drug_labels)"
# Codes the extraction does not know stay as numbers.
assert_query "the roles, sexes and routes of drug events are decoded" "
    SELECT (SELECT countIf(role NOT IN ('Suspect', 'Concomitant', 'Interacting')) / count() FROM $D.openfda_drug_event_drugs) < 0.001
       AND (SELECT countIf(route != '' AND match(route, '^[0-9]+\$')) / count() FROM $D.openfda_drug_event_drugs) < 0.001
       AND (SELECT countIf(patient_sex NOT IN ('Male', 'Female', 'Unknown', '')) / count() FROM $D.openfda_drug_events) < 0.001"
assert_query "every drug event has the date it was received" "
    SELECT countIf(receive_date IS NULL) / count() < 0.001 FROM $D.openfda_drug_events"
monitor_finish
