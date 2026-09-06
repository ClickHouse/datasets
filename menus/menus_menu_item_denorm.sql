-- All four tables joined together: one row per menu item with the dish, page and menu attributes.
ATTACH TABLE datasets.menus_menu_item_denorm UUID 'd74ca66d-8054-5990-8dad-454f8320a4f3'
(
    price Decimal64(3),
    high_price Decimal64(3),
    created_at DateTime,
    updated_at DateTime,
    xpos Float64,
    ypos Float64,
    dish_id UInt32,
    dish_name String,
    dish_description String,
    dish_menus_appeared UInt32,
    dish_times_appeared Int32,
    dish_first_appeared UInt16,
    dish_last_appeared UInt16,
    dish_lowest_price Decimal64(3),
    dish_highest_price Decimal64(3),
    menu_id UInt32,
    menu_name String,
    menu_sponsor String,
    menu_event String,
    menu_venue String,
    menu_place String,
    menu_physical_description String,
    menu_occasion String,
    menu_notes String,
    menu_call_number String,
    menu_keywords String,
    menu_language String,
    menu_date String,
    menu_location String,
    menu_location_type String,
    menu_currency String,
    menu_currency_symbol String,
    menu_status String,
    menu_page_count UInt16,
    menu_dish_count UInt16
)
ENGINE = MergeTree
ORDER BY (dish_name, created_at)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
