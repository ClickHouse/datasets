There is no update script.

The Open Gauquelin Database publishes one dump, last built on 2023-08-20, with no version number or
feed. `populate/run.sh` checks its MD5 and refuses a different file: if a new release appears, look
at what changed, update the MD5 and the row counts there and in `monitor/run.sh`, and run it again.
