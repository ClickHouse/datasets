-- Share of addresses with a PTR record per /8 block.
SELECT toUInt8(intDiv(toUInt32(ip), 16777216)) AS block, count() AS ips, round(avg(domain != '') * 100, 1) AS ptr_percent FROM rdns WHERE time = (SELECT max(time) FROM rdns) GROUP BY block ORDER BY block;
