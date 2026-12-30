-- commontraces.org: the images in the traces, mostly screenshots, byte for byte.
ATTACH TABLE datasets.commontraces_images UUID '872f1644-28ec-57e8-9ef2-9f4c24842210'
(
    trace_id String COMMENT 'commontraces.id',
    step UInt32 COMMENT 'The message it is attached to: commontraces_messages.step',
    number UInt16 COMMENT 'Position within the message, from 1',
    type LowCardinality(String) COMMENT 'image/png, image/jpeg, image/webp or image/gif',
    bytes UInt32 COMMENT 'Length of image, so that size queries need not read the images',
    image String CODEC(NONE) COMMENT 'The image file. Read it with FORMAT RawBLOB'
)
ENGINE = MergeTree
ORDER BY (trace_id, step, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
