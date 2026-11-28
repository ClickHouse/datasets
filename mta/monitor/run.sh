#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

for t in $(mta_tables) mta_subway_turnstiles; do
    assert_query "$t holds exactly the rows its ledger entries record" \
        "SELECT (SELECT count() FROM \`$DB\`.\`$t\`) = (SELECT sum(rows) FROM \`$DB\`.mta_units FINAL WHERE table_name = '$t') AND (SELECT count() FROM \`$DB\`.\`$t\`) > 0"
done

# The series that move daily lag the calendar by one to two weeks at the source.
assert_query "subway hourly ridership reaches the last 30 days" "SELECT max(transit_timestamp) >= now() - INTERVAL 30 DAY FROM \`$DB\`.mta_subway_hourly_ridership"
assert_query "bus hourly ridership reaches the last 30 days" "SELECT max(transit_timestamp) >= now() - INTERVAL 30 DAY FROM \`$DB\`.mta_bus_hourly_ridership"
assert_query "congestion zone entries reach the last 30 days" "SELECT max(toll_date) >= today() - 30 FROM \`$DB\`.mta_congestion_zone_entries"
assert_query "daily ridership reaches the last 14 days" "SELECT max(date) >= today() - 14 FROM \`$DB\`.mta_daily_ridership"
assert_query "service alerts reach the last 180 days" "SELECT max(date) >= now() - INTERVAL 180 DAY FROM \`$DB\`.mta_service_alerts"
# Monthly series, published a month or two after the month; alerts lag about three months.
assert_query "origin-destination estimates reach the last 120 days" "SELECT max(timestamp) >= now() - INTERVAL 120 DAY FROM \`$DB\`.mta_subway_od_ridership"
assert_query "bus segment speeds reach the last 120 days" "SELECT max(timestamp) >= now() - INTERVAL 120 DAY FROM \`$DB\`.mta_bus_segment_speeds"

assert_query "every LIRR occupancy row has one capacity per car, and one passenger count per car where it has any" \
    "SELECT countIf((notEmpty(passengers_by_car) AND length(passengers_by_car) != car_count) OR length(car_capacities) != car_count) = 0 FROM \`$DB\`.mta_lirr_occupancy"
assert_query "the turnstile series has every file the Wayback Machine held on 2026-11-28 (739)" \
    "SELECT count() >= 739 FROM \`$DB\`.mta_units FINAL WHERE table_name = 'mta_subway_turnstiles'"

# A new year of a series this dataset loads ("MTA Subway Schedules: 2027") is a new data.ny.gov
# dataset, which nothing would pick up. Find datasets whose name has the prefix of one we load.
catalog="$(mta_curl "https://api.us.socrata.com/api/catalog/v1" --max-time 300 \
    --data-urlencode 'domains=data.ny.gov' --data-urlencode 'q=MTA' --data-urlencode 'only=dataset' --data-urlencode 'limit=1000' \
    | python3 -I -c 'import json, sys; [print(r["resource"]["id"] + "\t" + r["resource"]["name"]) for r in json.load(sys.stdin)["results"]]')" \
    || { monitor_fail "could not read the data.ny.gov catalogue"; catalog=""; }
if [ -n "$catalog" ]; then
    ours="$(awk -F'\t' '{print $3}' <<<"$MTA_TABLES" | tr ' ' '\n')"
    prefixes="$(awk -F'\t' 'FILENAME == ARGV[1] {o[$0] = 1; next} ($1 in o) {sub(/:.*/, "", $2); print $2}' \
                <(printf '%s\n' "$ours") <(printf '%s\n' "$catalog") | sort -u)"
    prog='FILENAME == ARGV[1] {p[$0] = 1; next} FILENAME == ARGV[2] {o[$0] = 1; next} {n = $2; sub(/:.*/, "", n)} (n in p) && !($1 in o) {print $1 " " $2}'
    new="$(awk -F'\t' "$prog" <(printf '%s\n' "$prefixes") <(printf '%s\n' "$ours") <(printf '%s\n' "$catalog"))"
    if [ -n "$new" ]; then
        monitor_fail "data.ny.gov has datasets of a series mta loads that MTA_TABLES does not list: $(tr '\n' ';' <<<"$new")"
    else
        monitor_ok "no new dataset in the $(wc -l <<<"$prefixes") series loaded"
    fi
fi
monitor_finish
