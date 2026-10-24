# spot_fetch <start ISO> <end ISO>: fetches the price history of all regions for the window and inserts it.
spot_fetch() {
    local start="$1" end="$2"
    [ -s regions.tsv ] || aws ec2 describe-regions --all-regions --query 'Regions[].RegionName' --output text | tr '\t' '\n' > regions.tsv
    rm -f spot.*.json
    xargs -P 20 -I{} sh -c "aws ec2 describe-spot-price-history --region {} --start-time '$start' --end-time '$end' --output json > 'spot.{}.json' 2>/dev/null || rm -f 'spot.{}.json'" < regions.tsv
    ls spot.*.json >/dev/null 2>&1 || { warn "no data fetched for $start .. $end"; return 0; }
    ch_insert_local aws_spot_prices "
        SELECT extract(_file, '^spot\\.([^.]+)\\.') AS region, extract(t.AvailabilityZone, '[a-z]\$') AS az, t.InstanceType AS type,
               t.ProductDescription AS product, toDecimal64(t.SpotPrice, 6) AS price, parseDateTimeBestEffort(t.Timestamp) AS time, toDate(time) AS date
        FROM (SELECT _file, arrayJoin(SpotPriceHistory) AS t FROM file('spot.*.json', JSONEachRow,
              'SpotPriceHistory Array(Tuple(AvailabilityZone String, InstanceType String, ProductDescription String, SpotPrice String, Timestamp String))'))"
    rm -f spot.*.json
}
