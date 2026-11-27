#!/bin/bash
# Retry alg_random |U|=256 shard (full-node RAM; no python3 on compute).
# Env: HISTORIC_SHARD_INDEX (0-based), HISTORIC_SHARD_COUNT, HISTORIC_HIT_TIMEOUT_S
#SBATCH --job-name=hit-hist-hit-n256
#SBATCH --partition=multi
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=64
#SBATCH --mem=0
#SBATCH --time=48:00:00
#SBATCH --output=/home/pventura/jobs/historic_hit_alg_n256/slurm-%j.out
#SBATCH --error=/home/pventura/jobs/historic_hit_alg_n256/slurm-%j.err
#SBATCH --mail-type=BEGIN,END,FAIL,REQUEUE,TIME_LIMIT
#SBATCH --mail-user=pablogventura@gmail.com

set -euo pipefail
SHARD_INDEX="${HISTORIC_SHARD_INDEX:-0}"
SHARD_COUNT="${HISTORIC_SHARD_COUNT:-1}"
JOBDIR=/home/pventura/jobs/historic_hit_alg_n256/s${SHARD_INDEX}
mkdir -p "$JOBDIR/out" /home/pventura/jobs/historic_hit_alg_n256
# shellcheck source=/dev/null
source /home/pventura/src/OpenDefAlgSplitting/scripts/ccad/common.env.sh
ROOT=/home/pventura/src/OpenDefAlgSplitting
ENGINE=hit
REPEAT="${HISTORIC_REPEAT:-1}"
MODEL_TIMEOUT_S="${HISTORIC_HIT_TIMEOUT_S:-10800}"

ccad_header | tee "$JOBDIR/header.txt"
cd "$ROOT"
rm -f "$JOBDIR/DONE"
ccad_require_binary "$JOBDIR"

CORPUS="$ROOT/benches/scale/corpus_historic/full"
mapfile -t ALL < <(ls -1 "$CORPUS"/alg_random_n256_*.model 2>/dev/null | sort)
if [[ ${#ALL[@]} -eq 0 ]]; then
  ccad_write_done CORPUS_MISSING "$JOBDIR" "No alg_random_n256_*.model"
  exit 1
fi

MODELS=()
for i in "${!ALL[@]}"; do
  if (( i % SHARD_COUNT == SHARD_INDEX )); then
    MODELS+=("${ALL[$i]}")
  fi
done
echo "shard=${SHARD_INDEX}/${SHARD_COUNT} models=${#MODELS[@]} timeout_s=${MODEL_TIMEOUT_S}"

CSV="$JOBDIR/out/results_hit_historic_alg_n256_s${SHARD_INDEX}.csv"
echo "engine,model,ms,result" > "$CSV"
for m in "${MODELS[@]}"; do
  set +e
  line=$(timeout --signal=KILL "${MODEL_TIMEOUT_S}" \
    "$ROOT/target/release/opendefalgsplitting" \
    --bench --repeat "$REPEAT" --fragment qf --engine "$ENGINE" "$m" 2>"$JOBDIR/out/last.err" | \
    awk -F'\t' 'NF>=3 && $1!="model" {print; exit}')
  ec=$?
  set -e
  if [[ $ec -eq 124 ]] || [[ $ec -eq 137 ]]; then
    echo "${ENGINE},${m},,TIMEOUT" >> "$CSV"
    continue
  fi
  if [[ -z "${line:-}" ]]; then
    echo "${ENGINE},${m},,ERROR" >> "$CSV"
    continue
  fi
  model=$(printf '%s\n' "$line" | awk -F'\t' '{print $1}')
  ms=$(printf '%s\n' "$line" | awk -F'\t' '{print $2}' | sed 's/±.*//')
  res=$(printf '%s\n' "$line" | awk -F'\t' '{print $3}')
  echo "${ENGINE},${model},${ms},${res}" >> "$CSV"
done

# Patch full historic CSV by basename (bash + flock; no python3 on compute).
FULL="$ROOT/benches/scale/results/results_hit_historic.csv"
mkdir -p /home/pventura/jobs/historic_hit_alg_n256/out
cp -a "$CSV" /home/pventura/jobs/historic_hit_alg_n256/out/
if [[ -f "$FULL" ]]; then
  (
    flock 9
    declare -A PATCH=()
    while IFS= read -r row; do
      [[ "$row" == engine,* ]] && continue
      [[ -z "$row" ]] && continue
      model=${row#*,}
      model=${model%%,*}
      base=$(basename "$model")
      PATCH["$base"]="$row"
    done < "$CSV"
    tmp=$(mktemp)
    {
      echo "engine,model,ms,result"
      while IFS= read -r row; do
        [[ "$row" == engine,* ]] && continue
        [[ -z "$row" ]] && continue
        model=${row#*,}
        model=${model%%,*}
        base=$(basename "$model")
        if [[ -n "${PATCH[$base]+x}" ]]; then
          printf '%s\n' "${PATCH[$base]}"
        else
          printf '%s\n' "$row"
        fi
      done < "$FULL"
    } > "$tmp"
    mv -f "$tmp" "$FULL"
    echo "patched ${#PATCH[@]} rows into $FULL"
  ) 9>"${FULL}.lock"
fi
ccad_write_done OK "$JOBDIR" "RESULTS=$CSV" "SHARD=${SHARD_INDEX}/${SHARD_COUNT}" \
  "$(wc -l < "$CSV") lines" "TIMEOUT_S=$MODEL_TIMEOUT_S"
