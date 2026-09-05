-- Caviar prices by decade, with an example dish name for each decade.
SELECT
    round(toUInt32OrZero(extract(menu_date, '^\\d{4}')), -1) AS decade,
    count() AS items,
    round(avg(price), 2) AS avg_price,
    bar(avg(price), 0, 50, 100),
    any(dish_name) AS example
FROM menus_menu_item_denorm
WHERE menu_currency IN ('Dollars', '') AND decade > 0 AND decade < 2022 AND dish_name ILIKE '%caviar%'
GROUP BY decade
ORDER BY decade;
