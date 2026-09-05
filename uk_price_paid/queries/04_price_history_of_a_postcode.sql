-- Every sale in one postcode (primary key lookup).
SELECT date, price, type, is_new, duration, addr1, addr2, street FROM uk_price_paid WHERE postcode1 = 'SW1A' AND postcode2 = '1AA' ORDER BY date;
