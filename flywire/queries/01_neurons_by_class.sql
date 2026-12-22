-- What the fly brain is made of: neurons by super class and predicted neurotransmitter.
SELECT super_class, count() AS neurons, uniqExactIf(cell_type, cell_type != '') AS cell_types,
    countIf(top_nt = 'acetylcholine') AS acetylcholine, countIf(top_nt = 'gaba') AS gaba, countIf(top_nt = 'glutamate') AS glutamate, countIf(top_nt = 'dopamine') AS dopamine
FROM flywire_neurons
WHERE is_neuron
GROUP BY super_class
ORDER BY neurons DESC;
