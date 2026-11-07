-- Every page of every newspaper the Library of Congress has digitised and run through OCR:
-- American local news from 1756 to 1963, one row a page.
--
-- From the National Digital Newspaper Program's own bulk tarballs. There is no copyright on
-- these pages and the Library asserts none; see the dataset README.
--
-- `text` is raw OCR of nineteenth-century newsprint. It is not clean, and that is the shape
-- of the dataset rather than a defect: columns run together, long s is read as f, and a
-- damaged page produces damaged words. Searching it works; parsing it does not.
ATTACH TABLE datasets.chronicling_america_pages UUID '30bed15d-e137-5d72-bd7a-f1d8e26d0224'
(
    lccn LowCardinality(String) COMMENT 'Library of Congress control number, which identifies the newspaper: https://www.loc.gov/item/<lccn>/',
    date Date32 COMMENT 'The issue date printed on the paper',
    edition UInt8 COMMENT '1 for most days; a paper that printed twice has 2',
    page UInt16 COMMENT 'Sequence within the issue, counting from 1',
    batch LowCardinality(String) COMMENT 'The digitisation batch the page came in, which is also the tarball name: ak_albatross_ver01',
    text String CODEC(ZSTD(9)) COMMENT 'The OCR, as the scanning contractor produced it'
)
ENGINE = MergeTree
ORDER BY (lccn, date, edition, page)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
