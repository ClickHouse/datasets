-- Which networks each Nielsen TV market has a station for, as the stations report it.
SELECT nielsen_dma,
       count() AS stations,
       arraySort(groupUniqArray(network_affiliation)) AS networks
FROM fcc_broadcast_facilities
WHERE service = 'tv' AND nielsen_dma != '' AND network_affiliation != ''
GROUP BY nielsen_dma
ORDER BY stations DESC
LIMIT 1000;
