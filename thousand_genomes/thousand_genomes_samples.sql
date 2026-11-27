-- The 3,202 samples of the 1000 Genomes Project's high-coverage phased panel: the 2,504 unrelated
-- phase 3 individuals and 698 relatives (602 trios). `sample_index` is the position of the sample
-- in the VCFs, which is what thousand_genomes_variants' hap1_alt / hap2_alt / missing arrays hold.
ATTACH TABLE datasets.thousand_genomes_samples UUID 'b63285d3-063e-5d8a-9093-f666df363f14'
(
    sample_index UInt16,
    sample String COMMENT 'e.g. HG00096, NA12878',
    family String,
    father String COMMENT 'Sample id of the father in the panel, empty if none',
    mother String,
    sex LowCardinality(String) COMMENT 'male or female',
    population LowCardinality(String) COMMENT '26 populations: GBR, YRI, CHB, ...',
    superpopulation LowCardinality(String) COMMENT 'AFR, AMR, EAS, EUR, SAS'
)
ENGINE = MergeTree
ORDER BY sample_index
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
