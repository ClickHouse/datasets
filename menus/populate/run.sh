#!/usr/bin/env bash
# runner: inline
# mode: once
# Loads the NYPL "What's on the menu?" dump: four normalized tables plus a denormalized join.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws wget
create_tables

# The dump is versioned by its timestamp; NYPL publishes a new one occasionally.
DUMP="${MENUS_DUMP:-2021_08_01_07_01_17_data.tgz}"
URL="https://s3.amazonaws.com/menusdata.nypl.org/gzips/$DUMP"

cd "$WORK_DIR"
fetch "$URL" "$DUMP"
r2_upload "$DUMP" "$(r2_raw_prefix "$DUMP")"
tar xf "$DUMP"

# Only double quotes are used in the CSV; single quotes appear inside values. There are no NULLs.
OPTS=(--format_csv_allow_single_quotes 0 --input_format_null_as_default 0 --date_time_input_format best_effort)
for t in dish menu menu_page menu_item; do
    ch_query "TRUNCATE TABLE \`$DB\`.menus_$t"
done
ch_insert_file menus_dish      Dish.csv     CSVWithNames "${OPTS[@]}"
ch_insert_file menus_menu      Menu.csv     CSVWithNames "${OPTS[@]}"
ch_insert_file menus_menu_page MenuPage.csv CSVWithNames "${OPTS[@]}"
ch_insert_file menus_menu_item MenuItem.csv CSVWithNames "${OPTS[@]}"

ch_query "TRUNCATE TABLE \`$DB\`.menus_menu_item_denorm"
ch_query "
INSERT INTO \`$DB\`.menus_menu_item_denorm
SELECT
    price, high_price, created_at, updated_at, xpos, ypos,
    dish.id AS dish_id, dish.name AS dish_name, dish.description AS dish_description,
    dish.menus_appeared AS dish_menus_appeared, dish.times_appeared AS dish_times_appeared,
    dish.first_appeared AS dish_first_appeared, dish.last_appeared AS dish_last_appeared,
    dish.lowest_price AS dish_lowest_price, dish.highest_price AS dish_highest_price,
    menu.id AS menu_id, menu.name AS menu_name, menu.sponsor AS menu_sponsor, menu.event AS menu_event,
    menu.venue AS menu_venue, menu.place AS menu_place, menu.physical_description AS menu_physical_description,
    menu.occasion AS menu_occasion, menu.notes AS menu_notes, menu.call_number AS menu_call_number,
    menu.keywords AS menu_keywords, menu.language AS menu_language, menu.date AS menu_date,
    menu.location AS menu_location, menu.location_type AS menu_location_type, menu.currency AS menu_currency,
    menu.currency_symbol AS menu_currency_symbol, menu.status AS menu_status,
    menu.page_count AS menu_page_count, menu.dish_count AS menu_dish_count
FROM \`$DB\`.menus_menu_item AS menu_item
JOIN \`$DB\`.menus_dish AS dish ON menu_item.dish_id = dish.id
JOIN \`$DB\`.menus_menu_page AS menu_page ON menu_item.menu_page_id = menu_page.id
JOIN \`$DB\`.menus_menu AS menu ON menu_page.menu_id = menu.id"

rm -f Dish.csv Menu.csv MenuPage.csv MenuItem.csv
log "done: $(table_rows menus_menu_item_denorm) denormalized menu items"
