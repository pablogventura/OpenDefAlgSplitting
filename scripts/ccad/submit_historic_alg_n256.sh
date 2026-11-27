#!/usr/bin/env bash
# Submit alg_random |U|=256 retry shards (mem=0, timeout 3h, bash CSV patch).
# Env: HISTORIC_ENGINE=hit|merge|both
#      HISTORIC_SHARD_COUNT (default 3; 10 models/shard fits 48h at 3h/model)
#      HISTORIC_HIT_TIMEOUT_S / HISTORIC_MERGE_TIMEOUT_S (default 10800)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CCAD="$ROOT/scripts/ccad"
export HISTORIC_ENGINE="${HISTORIC_ENGINE:-both}"
export HISTORIC_HIT_TIMEOUT_S="${HISTORIC_HIT_TIMEOUT_S:-10800}"
export HISTORIC_MERGE_TIMEOUT_S="${HISTORIC_MERGE_TIMEOUT_S:-10800}"
export HISTORIC_REPEAT="${HISTORIC_REPEAT:-1}"
export HISTORIC_SHARD_COUNT="${HISTORIC_SHARD_COUNT:-3}"

mkdir -p \
  "${HOME}/jobs/historic_hit_alg_n256/out" \
  "${HOME}/jobs/historic_merge_alg_n256/out" \
  "$ROOT/benches/scale/results"

bash "$CCAD/prepare_release.sh"

n=$(ls "$ROOT/benches/scale/corpus_historic/full"/alg_random_n256_*.model 2>/dev/null | wc -l)
echo "alg_random n256 models=$n shards=$HISTORIC_SHARD_COUNT timeout_hit=${HISTORIC_HIT_TIMEOUT_S}s timeout_merge=${HISTORIC_MERGE_TIMEOUT_S}s"
if [[ "$n" -lt 1 ]]; then
  echo "error: missing alg_random_n256_*.model" >&2
  exit 1
fi

for eng in hit merge; do
  src="${HOME}/jobs/historic_${eng}/out/results_${eng}_historic.csv"
  dst="$ROOT/benches/scale/results/results_${eng}_historic.csv"
  if [[ -f "$src" && ( ! -f "$dst" || "$src" -nt "$dst" ) ]]; then
    cp -a "$src" "$dst"
  fi
done

submitted=()
: > "${HOME}/jobs/historic_hit_alg_n256/jobids.txt"
: > "${HOME}/jobs/historic_merge_alg_n256/jobids.txt"

for ((shard = 0; shard < HISTORIC_SHARD_COUNT; shard++)); do
  if [[ "$HISTORIC_ENGINE" == "hit" || "$HISTORIC_ENGINE" == "both" ]]; then
    jid=$(sbatch --parsable \
      --job-name="hit-hist-hit-n256-s${shard}" \
      --export=ALL,HISTORIC_HIT_TIMEOUT_S="$HISTORIC_HIT_TIMEOUT_S",HISTORIC_REPEAT="$HISTORIC_REPEAT",HISTORIC_SHARD_INDEX="$shard",HISTORIC_SHARD_COUNT="$HISTORIC_SHARD_COUNT" \
      "$CCAD/job_historic_hit_alg_n256.sbatch")
    echo "$jid" >> "${HOME}/jobs/historic_hit_alg_n256/jobids.txt"
    submitted+=("HIT_s${shard}=$jid")
  fi
  if [[ "$HISTORIC_ENGINE" == "merge" || "$HISTORIC_ENGINE" == "both" ]]; then
    jid=$(sbatch --parsable \
      --job-name="hit-hist-merge-n256-s${shard}" \
      --export=ALL,HISTORIC_MERGE_TIMEOUT_S="$HISTORIC_MERGE_TIMEOUT_S",HISTORIC_REPEAT="$HISTORIC_REPEAT",HISTORIC_SHARD_INDEX="$shard",HISTORIC_SHARD_COUNT="$HISTORIC_SHARD_COUNT" \
      "$CCAD/job_historic_merge_alg_n256.sbatch")
    echo "$jid" >> "${HOME}/jobs/historic_merge_alg_n256/jobids.txt"
    submitted+=("MERGE_s${shard}=$jid")
  fi
done

echo "SUBMITTED historic alg_n256 ${submitted[*]} ENGINE=$HISTORIC_ENGINE"
squeue -u "${USER}"
