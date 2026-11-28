-- Records that were deleted - spam, test records, bad imports. Only the key survives; the type
-- of thing it was is in its prefix (/books/, /works/, /authors/).
ATTACH TABLE datasets.openlibrary_deletes UUID '18720b16-bb13-5c93-ae04-06f2c312b247'
(
    key String,
    revision UInt32,
    created Nullable(DateTime64(6)) COMMENT 'When the record that was deleted had been created',
    modified DateTime64(6) COMMENT 'When it was deleted'
)
ENGINE = MergeTree
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
