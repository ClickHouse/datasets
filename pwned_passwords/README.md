# Pwned passwords — the SHA-1 of every password seen in a breach, and how often

The SHA-1 of every password Have I Been Pwned has seen in a public breach, with how many times it
appeared. There are no passwords here — only hashes and frequencies — and none is sent anywhere to
build it: the API is k-anonymous, you ask for a five-character hash prefix and get every suffix under
it, so the whole corpus is 16^5 = 1,048,576 requests.

It is the reference for "has this password already leaked", and as a dataset it is a striking
distribution: almost every hash appears once, and a few appear tens of millions of times.

The corpus has grown a long way past the 850 million it is usually quoted at — a five-character prefix
returns two to two and a half thousand suffixes, so the whole thing is around 2.1 billion hashes.

- Source: https://api.pwnedpasswords.com/range/ (https://haveibeenpwned.com/Passwords)
- Updates: monthly, refetched whole — the API cannot say what changed, and counts only go up
- License: the Pwned Passwords data is released under a Creative Commons license by Troy Hunt; see
  https://haveibeenpwned.com/FAQs

## Tables

| Table | Rows | Description |
|---|---|---|
| `pwned_passwords` | ~2.1 B | `hash` — the uppercase hex SHA-1 — and `count` |

Ordered by `hash`, so a lookup is an index seek:

```sql
SELECT count FROM pwned_passwords WHERE hash = upper(hex(SHA1('password')));
```

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table pwned_passwords`.

## Example queries

See [`queries/`](queries/).
