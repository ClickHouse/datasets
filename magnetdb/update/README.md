There is no update script yet.

MagnetDB is released as numbered versions, not a stream: the 2024 release (OSF project
[9eh47](https://osf.io/9eh47/), Academic Torrents info hash `1ce8202af7a500469177ed99de5cd9bf66078de0`)
is the only one so far. The authors say they will add a release every year. `populate/run.sh`
checks the info hash of the `.torrent` it fetches from OSF and stops if it changed. When a new
release appears, its schema and row counts must be checked and the loader updated to match.
