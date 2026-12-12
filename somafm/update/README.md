There is no update script.

The source is frozen. inktrap's collector wrote to
[somafm-json](https://github.com/inktrap/somafm-json) every half hour or so from 2023-08-26 and
stopped on 2023-09-04; the loader is pinned to that last commit. SomaFM itself keeps no play
history beyond the last twenty or so songs per channel, and its robots.txt disallows automated
reads of the song lists, so this collection does not poll it. The dataset is loaded once by
`populate/run.sh` and left alone.
