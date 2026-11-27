-- Criteo 1 TB click logs: 24 days of display advertising traffic, 2015-02-15 .. 2015-03-10.
-- CC BY-NC-SA 4.0, Criteo AI Lab: see LICENSE-criteo.md. Redistributed under the same terms.
-- A missing value is NULL, as in the source; it is not the same thing as 0.
-- icat* are the 32-bit hashes the source writes as eight hex characters, as numbers:
-- lower(leftPad(hex(icat1), 8, '0')) gives the source's string back.
ATTACH TABLE datasets.criteo UUID '040c0eab-5fff-5e42-b110-7cf6487a32fa'
(
    date Date,
    clicked UInt8,
    int1 Nullable(Int32), int2 Nullable(Int32), int3 Nullable(Int32), int4 Nullable(Int32),
    int5 Nullable(Int32), int6 Nullable(Int32), int7 Nullable(Int32), int8 Nullable(Int32),
    int9 Nullable(Int32), int10 Nullable(Int32), int11 Nullable(Int32), int12 Nullable(Int32),
    int13 Nullable(Int32), icat1 Nullable(UInt32), icat2 Nullable(UInt32), icat3 Nullable(UInt32),
    icat4 Nullable(UInt32), icat5 Nullable(UInt32), icat6 Nullable(UInt32), icat7 Nullable(UInt32),
    icat8 Nullable(UInt32), icat9 Nullable(UInt32), icat10 Nullable(UInt32), icat11 Nullable(UInt32),
    icat12 Nullable(UInt32), icat13 Nullable(UInt32), icat14 Nullable(UInt32),
    icat15 Nullable(UInt32), icat16 Nullable(UInt32), icat17 Nullable(UInt32),
    icat18 Nullable(UInt32), icat19 Nullable(UInt32), icat20 Nullable(UInt32),
    icat21 Nullable(UInt32), icat22 Nullable(UInt32), icat23 Nullable(UInt32),
    icat24 Nullable(UInt32), icat25 Nullable(UInt32), icat26 Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (date, icat1)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 43200;
