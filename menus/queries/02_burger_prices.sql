-- Burger prices by decade.
SELECT
    round(toUInt32OrZero(extract(menu_date, '^\\d{4}')), -1) AS decade,
    count() AS items,
    round(avg(price), 2) AS avg_price,
    bar(avg(price), 0, 50, 100)
FROM menus_menu_item_denorm
WHERE menu_currency = 'Dollars' AND decade > 0 AND decade < 2022 AND dish_name ILIKE '%burger%'
GROUP BY decade
ORDER BY decade;
