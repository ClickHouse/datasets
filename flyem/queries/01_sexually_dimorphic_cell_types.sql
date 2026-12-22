-- The cell types that differ between the male and the female fly brain, with how many neurons of each the male has and what they signal with.
SELECT type, any(dimorphism) AS difference, any(superclass) AS superclass, count() AS neurons, any(consensus_nt) AS transmitter
FROM flyem_malecns_neurons
WHERE dimorphism != '' AND type != ''
GROUP BY type
ORDER BY neurons DESC, type
LIMIT 1000;
