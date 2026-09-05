#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows menus_dish 400000
assert_min_rows menus_menu 17000
assert_min_rows menus_menu_page 60000
assert_min_rows menus_menu_item 1300000
assert_min_rows menus_menu_item_denorm 1300000
assert_query "every menu item is present in the denormalized table" \
    "SELECT (SELECT count() FROM \`$DB\`.menus_menu_item_denorm) = (SELECT count() FROM \`$DB\`.menus_menu_item AS i JOIN \`$DB\`.menus_dish AS d ON i.dish_id = d.id JOIN \`$DB\`.menus_menu_page AS p ON i.menu_page_id = p.id JOIN \`$DB\`.menus_menu AS m ON p.menu_id = m.id)"
monitor_finish
