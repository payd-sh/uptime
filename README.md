# payd uptime

Reads `/health` on payd.sh, app.payd.sh and testnet.payd.sh every 15 minutes
(`.github/workflows/health.yml`). A run fails, and GitHub mails the workflow's
creator, when a host:

- doesn't answer, or answers `ok` other than `true`;
- has its chain watch off or stale, or no chain pass for 30 minutes;
- has a chain that cannot settle, because too few of its sources answer
  (`chain.unreachable`, which payd leaves out when there is none);
- has a coin paused while its price settles (`rates.paused`).

Each host is its own job, so the failed job's name says which one. GitHub's
schedule can run 5 to 15 minutes late.

`keepalive.yml` makes one empty commit a month, because GitHub switches off
scheduled workflows in a public repository after 60 days without activity.

`bash test/health.test.sh` runs the check against made-up answers. It needs `jq`.

Only public URLs are read. Nothing here holds a secret.
