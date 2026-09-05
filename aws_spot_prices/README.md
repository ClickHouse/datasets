# AWS EC2 spot prices

The spot price history of every EC2 instance type in every availability zone of every AWS region,
collected every five minutes from the `DescribeSpotPriceHistory` API. Each row is a price change.

- Source: AWS EC2 API (requires AWS credentials with `ec2:DescribeSpotPriceHistory`; the API only returns 90 days of history)
- Updates: every 5 minutes

## Tables

| Table | Rows | Description |
|---|---|---|
| `aws_spot_prices` | growing | (region, az letter, instance type, product description, price, time); ReplacingMergeTree deduplicates repeated fetches |

## Example queries

See [`queries/`](queries/).
