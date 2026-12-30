-- A substance by any of its names: its identifier, structure, and codes in other registries.
SELECT unii, substance_class, structure.formula, structure.smiles,
    arrayFilter((system, kind) -> kind = 'PRIMARY', codes.code_system, codes.`type`) AS registries,
    arrayFilter((code, kind) -> kind = 'PRIMARY', codes.code, codes.`type`) AS primary_codes,
    names.name AS all_names
FROM openfda_substances
WHERE has(names.name, 'CAFFEINE');
