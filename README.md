# payd uptime

Reads `/health` on payd.sh, app.payd.sh and testnet.payd.sh about every 15 minutes
(`.github/workflows/health.yml`). A host fails when it:

- doesn't answer, or answers `ok` other than `true`;
- has its chain watch off or stale, or no chain pass for 30 minutes;
- has a chain that cannot settle, because too few of its sources answer
  (`chain.unreachable`, which payd leaves out when there is none);
- has a coin paused while its price settles (`rates.paused`).

A host that fails is read again 4 minutes later, and only the second reading counts:
payd calls its chain watch stale for a few minutes after every restart.

## The alarm

Each host has its own issue here, assigned to the person named in `health.yml` (`ALARM`).
It opens when the host fails, gets a comment when the reason changes, and closes when the
host passes. GitHub mails that person each time, if their notification settings allow it.

## The timing

Each run reads at once, waits 15 minutes and starts the next run. In an hour's test on 28
December 2026, two readings of a host were 15 minutes to 15 and a half apart.

GitHub's own schedule is not used for this. Asked for every 15 minutes, it ran 81 times
between 30 November and 27 December 2026: 6.5 hours apart in the median, 26 hours at
most. `restart.yml` is still on that schedule. It starts the runs again if a GitHub fault
stopped them, so after such a fault nothing is read for some hours, a day at worst.

The wait is the wait timer of the environment `every-15-minutes`, which uses no runner. If
the timer is missing, the job waits on a runner and its run shows a warning.

## By hand

- Set the timer, once: Settings, Environments, `every-15-minutes`, Wait timer, 15 minutes.
- Start the runs: `gh workflow run restart.yml`. It does nothing when they are going.
- Read the hosts once: `gh workflow run health.yml`. This opens no issue.
- Stop the runs: `gh workflow disable restart.yml`, then cancel the health run that is
  waiting.

`keepalive.yml` makes one empty commit a month, because GitHub switches off
scheduled workflows in a public repository after 60 days without activity.

`test/health.test.sh`, `test/alarm.test.sh` and `test/runs.test.sh` run the workflows' own
steps against made-up answers. They need `bash` and `jq`.

Only public URLs are read. Nothing here holds a secret.
