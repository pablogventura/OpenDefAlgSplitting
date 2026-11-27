# Historic families campaign (Rust HIT vs IsoType merge)

Narrative and operational notes for the regenerable historic-family suite
used in the QF-splitting paper. Generators come from the thesis Python tree
(`testing/generadores/`, originally branch `python`). Engines are **Rust only**.

Related files:

- Manifest: `benches/scale/manifest_historic.json`
- Corpus generator: `scripts/generate_historic_corpus.py` (gitignored output under `benches/scale/corpus_historic/`)
- Local bench: `scripts/run_historic_bench.sh`
- Plots: `scripts/plot_historic_families.py` -> `benches/scale/results/historic_plot/`
- Serafin job log: `benches/scale/results/SERAFIN_HISTORIC_JOBS.md`
- Cluster howto: `docs/CCAD_SERAFIN.md`

## Design

| Item | Choice |
|------|--------|
| Families | `boole`, `grupo_abeliano_diverso`, `alg_random` |
| Sizes | `|U| = 2^i` for `i in {3..8}` -> 8, 16, 32, 64, 128, **256** |
| Density | **30** instances per (family, size) |
| Targets | Random QF formulas (`formulaaleatoria.py`); Rust parser materializes extensions |
| Engines | `--engine hit` and `--engine merge` (megahit IsoType) |
| Full corpus | **540** models (3 x 6 x 30) |

Local pilot through `|U|=128` (450 models) agreed **450/450**. After adding 256,
completed pairs from the first full Serafin pass agreed **510/510** (all non-timeout).

Notable medians (first Serafin CSV with `|U|<=256`, TIMEOUT excluded from medians):

- Boolean at 128: merge/HIT ~**759x**; at 256 ~**5e3x**
- Abelian at 256: merge/HIT ~**24x**
- `alg_random` at 128: ~**1.7x**; at 256 almost all timed out under 1 h (see below)

## Serafin chronology

### Full suite, reduced RAM (jobs 410549 / 410550)

- Request: `--cpus-per-task=64 --mem=64G` (CCAD rejects fewer than ~60 CPUs/node).
- Earlier attempt with `mem=0` sat long in `Priority`; lowering RAM to 64G was tried
  after discovering default Rayon is ~8 threads and models run **sequentially**.
- Both jobs **ran** (~25 h HIT, ~19 h MERGE) and wrote full CSVs (540 models),
  then Slurm marked **OUT_OF_MEMORY** (100% of 64 GiB).
- Outcomes: HIT 514 DEFINABLE + 26 TIMEOUT; MERGE 510 DEFINABLE + 30 TIMEOUT.
- All TIMEOUTs were **`alg_random` n256** only.
- Agreement on pairs where both finished: **510/510**.

Lesson: 64 GiB is enough for Boolean/abelian through 256, but too tight for
`alg_random` n256 peak (and/or interacts with kill vs timeout accounting).

### Retry 1: only `alg_random` n256, full-node RAM (417787 / 417788)

- `--mem=0` (~252 GiB), timeout 3600 s, 30 models each.
- Bench finished with the **same** TIMEOUT counts (HIT 4 DEFINABLE + 26 TIMEOUT;
  MERGE 30 TIMEOUT). Peak RSS ~76 GiB (HIT) / ~149 GiB (MERGE): **not OOM**.
- Job exit **127**: patch step called `python3`, missing on compute nodes.
- Conclusion: remaining TIMEOUTs are real **1 h wall** limits, not RAM.

### Retry 2: 3 h timeout, 3 shards (428441-428446)

- Shards of ~10 models (fits 48 h wall at 3 h/model), bash+flock CSV patch (no Python).
- Stuck for months as `PENDING (user env retrieval failed requeued held)`.
- **Never ran.** Cancelled 2026-11-27.

### Retry 3: resubmit (446483-446488)

- Same shard design; submitted 2026-11-27; see `SERAFIN_HISTORIC_JOBS.md`.

## Cluster constraints (CCAD Serafin)

1. **Must request ~full node CPUs** (`--cpus-per-task=64`). Asking for 8 CPUs is
   rejected: "debe solicitar al menos 60".
2. `--mem=0` = entire node memory; `--mem=64G` can still take a full node via CPUs
   but caps cgroup RAM (risk of OOM kill).
3. Partition `multi`: wall max **2 days**; often long `Priority` / `Resources` queues.
4. Compute nodes often lack `python3` on PATH: do CSV analysis/patch on **login**,
   or use bash/`flock` (as in `job_historic_*_alg_n256.sbatch`).
5. Build release on **login** (`prepare_release.sh`); never rsync laptop `target/release`
   (glibc mismatch).

## Mail and stuck-job alerts

Slurm `--mail-type=END,FAIL` only fires when a job **starts failing/ending**.
Jobs that sit forever in PENDING/held (Retry 2) produce **no** mail.

Historic sbatch scripts now use:

```text
--mail-type=BEGIN,END,FAIL,REQUEUE,TIME_LIMIT
--mail-user=pablogventura@gmail.com
```

That still does **not** cover silent holds. For that, cron on the Serafin login:

```bash
# installed example (hourly):
15 * * * * bash $HOME/src/OpenDefAlgSplitting/scripts/ccad/watch_jobs_stuck_mail.sh \
  >>$HOME/jobs/watch_stuck/cron.log 2>&1
```

`scripts/ccad/watch_jobs_stuck_mail.sh` mails once per job id if the job is
held/blocked or PENDING longer than `PENDING_HOURS` (default 24).

## How to regenerate / resubmit

Local corpus + plots:

```bash
python3 scripts/generate_historic_corpus.py \
  --manifest benches/scale/manifest_historic.json \
  --out benches/scale/corpus_historic
# then run_historic_bench.sh / plot_historic_families.py (see SCALE_SUITE.md)
```

Full Serafin suite (540 models):

```bash
HISTORIC_ENGINE=both bash scripts/ccad/sync_and_submit_historic.sh
```

Only `alg_random` n256 shards (3 h timeout, `mem=0`):

```bash
# on login after rsync + prepare_release:
HISTORIC_ENGINE=both HISTORIC_SHARD_COUNT=3 \
  HISTORIC_HIT_TIMEOUT_S=10800 HISTORIC_MERGE_TIMEOUT_S=10800 \
  bash scripts/ccad/submit_historic_alg_n256.sh
```

After shards complete, pull CSVs from `~/jobs/historic_*_alg_n256/` and
`~/src/OpenDefAlgSplitting/benches/scale/results/`, replot, update paper figs.

## Paper pointers

Manuscript (`paper-splitting`): figures `hit_vs_merge_historic_*.pdf`, captions
note `|U|` through 256 and 510/510 agree on completed pairs while random n256
re-runs. Claim ledger row: Rust historic families.
