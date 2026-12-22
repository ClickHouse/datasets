-- Trades on European exchanges, from the 15-minute-delayed post-trade files that MiFIR Article 13
-- obliges every venue to publish free of charge: Deutsche Boerse, Nasdaq Nordic and Baltic, Cboe Europe and gettex.
--
-- The venues delete the files after a day or two, so this table is the only place the history is
-- kept. It starts when the collector was first run.
--
-- Not for commercial use without a licence from the venue. See README.md for each venue's terms.
ATTACH TABLE datasets.mifid_trades UUID '390ebc12-eda3-56ce-bf44-5a51de8afa6b'
(
    date Date COMMENT 'Day of the source file (UTC), which is the day of publication. A deferred trade can have been executed earlier: see time',
    isin LowCardinality(String) COMMENT 'ISIN of the instrument',
    time DateTime64(9, 'UTC') COMMENT 'When the trade was executed. Nanoseconds from Deutsche Boerse, microseconds from the others',
    price Nullable(Decimal(28, 10)) COMMENT 'In price_currency if price_notation is MONE, percent of nominal if PERC. NULL if the venue published none',
    missing_price LowCardinality(String) COMMENT 'Why there is no price: PNDG pending, NOAP not applicable. EEX and Eurex write a U',
    price_currency LowCardinality(String) COMMENT 'ISO 4217. GBX is pence',
    price_notation LowCardinality(String) COMMENT 'MONE money, PERC percent, YIEL yield, BAPO basis points. The Eurex and EEX files carry a numeric code of their own',
    quantity Nullable(Decimal(28, 10)) COMMENT 'Number of units. 0 in most rows of the certificate feeds, DXSC and GETTEX_MUND, as published. NULL where only notional_amount is given',
    notional_amount Nullable(Decimal(28, 10)) COMMENT 'Published for bonds and derivatives, NULL otherwise',
    notional_currency LowCardinality(String),
    measurement_quantity Nullable(Decimal(28, 10)) COMMENT 'Quantity in measurement_unit, for commodity derivatives',
    measurement_unit LowCardinality(String) COMMENT 'E.g. MWh',
    venue LowCardinality(String) COMMENT 'MIC of the venue of execution. SINT is a systematic internaliser, XOFF is off venue',
    feed LowCardinality(String) COMMENT 'The file series the row came from: DETR Xetra, DFRA Frankfurt, DXSC Frankfurt certificates, DGAT Tradegate, DEUR Eurex, DEEX and DPOW EEX, NASDAQ_<asset class>, CBOE_<venue>, GETTEX_<segment>',
    file_time DateTime('UTC') COMMENT 'The minute in the name of the source file, midnight for daily files. (feed, file_time) identifies the file',
    publication_time Nullable(DateTime64(9, 'UTC')) COMMENT 'When the venue first published the trade. NULL for gettex, which does not say',
    publication_venue LowCardinality(String) COMMENT 'MIC of the venue or APA that published it',
    trading_system LowCardinality(String) COMMENT 'CLOB order book, PATS periodic auction, QDTS quote driven, RFQT request for quote, RETL, OTHR',
    transaction_id String COMMENT 'As published. A cancellation or amendment repeats the id of the trade it refers to. Empty for gettex',
    flags Array(LowCardinality(String)) COMMENT 'Post-trade flags: ALGO algorithmic, BENC benchmark, CANC cancellation, AMND amendment, RFPT reference price, ...'
)
ENGINE = MergeTree
ORDER BY (date, isin, time)
-- Without the second setting a delete waits for 20 free merge threads, which this server seldom has.
SETTINGS disk = 'datasets', number_of_free_entries_in_pool_to_execute_mutation = 0, refresh_parts_interval = 3600
COMMENT 'Trades on European exchanges, from the delayed post-trade files published under MiFIR Article 13. Source: Deutsche Boerse, Nasdaq, Cboe Europe, gettex. Data delayed at least 15 minutes. Not for commercial use without a licence from the venue.';
