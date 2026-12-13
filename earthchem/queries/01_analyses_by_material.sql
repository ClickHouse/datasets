-- What PetDB holds: analyses by type, material and mineral
-- One row of earthchem_analyses is one analysis of one material of one sample. Mineral analyses
-- (microprobe spots on olivine, pyroxene, plagioclase, spinel...) outnumber whole-rock ones;
-- glass is the quenched rim of a submarine pillow lava, PetDB's original subject.
SELECT analysis_type,
       analyzed_material,
       if(mineral_name = '', '-', mineral_name) AS mineral,
       count() AS analyses,
       uniqExact(sample_id) AS samples,
       uniqExact(citation_id) AS papers
FROM earthchem_analyses
GROUP BY ALL
ORDER BY analyses DESC
LIMIT 1000;
