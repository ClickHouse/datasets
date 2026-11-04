-- Third-party domains most often loaded as scripts (analytics, ads, CDNs).
SELECT arrayJoin(external_scripts_domains) AS d, count() AS sites FROM minicrawl_processed WHERE date = (SELECT max(date) FROM minicrawl_processed) GROUP BY d ORDER BY sites DESC LIMIT 1000;
