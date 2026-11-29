-- Olivine forsterite content, from mantle peridotite to basalt phenocrysts
-- Fo = 100 Mg/(Mg+Fe) of olivine, as PetDB's end-member calculation gives it (FO[EM], mol%).
-- Mantle olivine clusters tightly around Fo 89-92; olivine that grew in a basalt magma spreads
-- lower as the melt evolves. One row per rock class of the host sample.
SELECT rock_class,
       count() AS olivines,
       round(quantile(0.1)(value), 1) AS fo_p10,
       round(median(value), 1) AS fo_median,
       round(quantile(0.9)(value), 1) AS fo_p90,
       bar(median(value) - 70, 0, 25, 30) AS median_bar
FROM earthchem_values
WHERE variable = 'FO[EM]' AND mineral_name = 'OLIVINE' AND value BETWEEN 50 AND 100
GROUP BY rock_class
HAVING olivines >= 500
ORDER BY fo_median DESC;
