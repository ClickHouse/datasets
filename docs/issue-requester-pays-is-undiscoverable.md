# Requester-pays S3 buckets: no setting, a config key that does not work, and an error that blames your credentials

## Summary

Reading a requester-pays bucket needs the header `x-amz-request-payer: requester` on **every**
S3 request. ClickHouse can send it, and in exactly one way: `headers()` as an argument of the
`s3()` table function. Three things make that very hard to arrive at.

1. **There is no setting.** Nothing in `system.settings` or `system.server_settings` matches
   `payer` or `requester`, so the natural first move — look for the knob — returns nothing and
   reasonably suggests the feature does not exist.
2. **The documented endpoint-config key does not work.** An `<s3><endpoint>` block takes a
   `header` entry, documented as "adds specified HTTP header to a request to given endpoint".
   It is not applied to reads: neither to the `HeadObject` that sizes a single key, nor to the
   `ListObjectsV2` behind a glob, nor by `ENGINE = S3`. Only the table-function argument works.
3. **The error says the opposite of what is wrong.** A failed `HeadObject` has no response
   body, so AWS's actual reason never reaches the user, and ClickHouse fills the gap with a
   guess:

   ```
   Code: 499. Failed to get object info for key src/arXiv_src_manifest.xml in bucket arxiv:
   No response body.. HTTP response code: 403, error type: ACCESS_DENIED.
   Please check your AWS credentials and permissions
   ```

   The credentials are correct. The same credentials list the bucket from the AWS CLI a second
   earlier. The advice sends you to IAM for however long it takes to stop believing it.

The combination costs hours. This collection's arXiv loader had been shipped with a note
saying ClickHouse could not read requester-pays buckets at all, then corrected to say it could
via the endpoint config, and neither was right.

## Reproduction

`s3://arxiv` is a public requester-pays bucket, so anyone with AWS credentials can run this.
The manifest is 5.8 MB and the whole reproduction costs a handful of GET requests.

ClickHouse 26.11.1.705.

`/etc/clickhouse-server/config.d/rp.yaml`, using the documented endpoint-scoped form:

```yaml
s3:
  arxiv_requester_pays:
    endpoint: 'https://arxiv.s3.us-east-1.amazonaws.com/'
    access_key_id: '...'
    secret_access_key: '...'
    session_token: '...'          # only for temporary credentials
    header: 'x-amz-request-payer: requester'
```

```sql
-- 1. exact key, header from the endpoint config only
SELECT count() FROM s3('https://arxiv.s3.us-east-1.amazonaws.com/src/arXiv_src_manifest.xml',
                       LineAsString);
-- Code: 499 ... HTTP response code: 403 ... Please check your AWS credentials and permissions

-- 2. the same thing with the header at the call site
SELECT count() FROM s3('https://arxiv.s3.us-east-1.amazonaws.com/src/arXiv_src_manifest.xml',
                       LineAsString, headers('x-amz-request-payer' = 'requester'));
-- 164524

-- 3. a glob, so the first request is ListObjectsV2 rather than HeadObject
SELECT count() FROM s3('https://arxiv.s3.us-east-1.amazonaws.com/src/arXiv_src_manifest*',
                       LineAsString);
-- Code: 499, the same

-- 4. the same glob with the header at the call site
SELECT count() FROM s3('https://arxiv.s3.us-east-1.amazonaws.com/src/arXiv_src_manifest*',
                       LineAsString, headers('x-amz-request-payer' = 'requester'));
-- 164524
```

And the table engine, which has no `headers()` argument to fall back on:

```sql
CREATE TABLE rp_probe (line String)
ENGINE = S3('https://arxiv.s3.us-east-1.amazonaws.com/src/arXiv_src_manifest.xml', LineAsString);
-- Code: 499 at schema inference, the same 403
```

That the credentials are fine is worth demonstrating in the same breath, because the error
says they are not:

```
$ aws s3 ls --request-payer requester s3://arxiv/src/arXiv_src_manifest.xml
2026-11-07 11:38:25    5841572 arXiv_src_manifest.xml
```

## What this means in practice

The call-site `headers()` argument is the only working form, and it forces an unpleasant
trade. Credentials belong in the endpoint config — a secret in a query is a secret in
`system.query_log` — but the header has to be at the call site, so the two halves of one
endpoint's configuration end up in two places, and every call site has to remember the half
that is not in the config. Miss it on one query in thirty and that query fails with a message
about IAM.

`ENGINE = S3` and any `s3_plain`/`s3` **disk** over a requester-pays bucket appear to have no
working form at all, since neither takes a `headers()` argument. We have not needed one, so
this is not confirmed beyond the `CREATE TABLE` above.

## Suggested fixes, in order of how much they would have helped

1. **A setting.** `s3_request_payer = 'requester'` (query level, and as an endpoint-config and
   disk key) would be the first thing anyone finds, and would work everywhere object storage is
   read rather than only in one table function. AWS's own SDKs model it as a first-class
   request field rather than a raw header, which is a hint that the header is not a good
   interface.
2. **Make the endpoint config's `header` do what it says.** It is documented as applying to
   requests to that endpoint; it should at least reach `HeadObject` and `ListObjectsV2`, which
   are the two requests that come before any read.
3. **Stop guessing in the error.** "Please check your AWS credentials and permissions" is
   appended to a 403 that carried no body and therefore no reason. For `HeadObject`
   specifically, AWS never sends one — the S3 API returns status only — so the message could
   say so, and could mention that a 403 on a bucket that lists fine from the CLI usually means
   a missing `x-amz-request-payer`.

## Notes

- `session_token` in the endpoint config does work, and is needed for AWS Identity Center
  credentials. Without it the failure is the same bare 403, which is a smaller instance of the
  same problem: several distinct causes all produce one indistinguishable message.
- Searching `system.settings` for `%request_payer%` finds nothing and proves nothing. This
  collection wrote "ClickHouse cannot read requester-pays buckets" on that basis, which was
  wrong.
