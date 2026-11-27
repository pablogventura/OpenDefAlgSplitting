# Serafin historic-family jobs (with |U|=256)

Full narrative: [`docs/HISTORIC_FAMILIES_SERAFIN.md`](../../docs/HISTORIC_FAMILIES_SERAFIN.md).

## Full suite (540 models)

- HIT **410549** / MERGE **410550** (`--mem=64G`): ran; CSV complete; Slurm `OUT_OF_MEMORY`
- HIT: 514 DEFINABLE, 26 TIMEOUT (all `alg_random` n256)
- MERGE: 510 DEFINABLE, 30 TIMEOUT (all `alg_random` n256)
- Agreement on completed pairs: **510/510**

Local: `benches/scale/results/results_{hit,merge}_historic.csv`

## Retry 1 - alg_random n256, mem=0, timeout 1h

- HIT **417787** / MERGE **417788**: same TIMEOUT counts; peak ~76 / ~149 GiB (not OOM)
- FAILED exit 127: `python3` missing on compute during CSV patch

## Retry 2 - shards, timeout 3h (never ran)

- **428441-428446**: `user env retrieval failed requeued held` (Sep-Nov 2026)
- Cancelled 2026-11-27

## Retry 3 - resubmitted 2026-11-27

| Engine | Shard jobs |
|--------|------------|
| HIT | **446483**, **446485**, **446487** (s0-s2) |
| MERGE | **446484**, **446486**, **446488** (s0-s2) |

- 3 shards x ~10 models; timeout **10800 s**; wall 48h; `mem=0`; bash+flock patch
- Mail: `BEGIN,END,FAIL,REQUEUE,TIME_LIMIT` -> `pablogventura@gmail.com`
- Stuck-queue watchdog: `scripts/ccad/watch_jobs_stuck_mail.sh` (hourly cron on login)

Pull when shard `DONE` files exist under `~/jobs/historic_*_alg_n256/s*/DONE`.
