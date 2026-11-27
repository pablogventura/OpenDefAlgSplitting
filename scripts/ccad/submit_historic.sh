#!/usr/bin/env bash
# Build release if needed, ensure historic corpus, submit HIT+merge jobs.
# Env: HISTORIC_ENGINE=hit|merge|both (default both)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CCAD="$ROOT/scripts/ccad"
export HISTORIC_ENGINE="${HISTORIC_ENGINE:-both}"
export HISTORIC_HIT_TIMEOUT_S="${HISTORIC_HIT_TIMEOUT_S:-3600}"
export HISTORIC_MERGE_TIMEOUT_S="${HISTORIC_MERGE_TIMEOUT_S:-3600}"
export HISTORIC_REPEAT="${HISTORIC_REPEAT:-1}"

mkdir -p \
  "${HOME}/jobs/historic_hit/out" \
  "${HOME}/jobs/historic_merge/out" \
  "$ROOT/benches/scale/results" \
  "$ROOT/benches/scale/corpus_historic"

bash "$CCAD/prepare_release.sh"

CORPUS="$ROOT/benches/scale/corpus_historic/full"
need_gen=0
if [[ ! -d "$CORPUS" ]] || [[ -z "$(ls -A "$CORPUS"/*.model 2>/dev/null || true)" ]]; then
  need_gen=1
elif ! ls "$CORPUS"/*_n256_* >/dev/null 2>&1; then
  need_gen=1
fi
if [[ "$need_gen" -eq 1 ]]; then
  echo "Generating historic corpus (incl. |U|=256)..."
  py=python3
  if ! command -v python3 >/dev/null 2>&1; then
    if [[ -x /usr/bin/python3 ]]; then py=/usr/bin/python3
    else echo "error: need python3 to generate corpus" >&2; exit 1
    fi
  fi
  "$py" "$ROOT/scripts/generate_historic_corpus.py" \
    --manifest "$ROOT/benches/scale/manifest_historic.json" \
    --out "$ROOT/benches/scale/corpus_historic"
fi

n_models=$(find "$CORPUS" -name '*.model' | wc -l)
echo "corpus models=$n_models"

submitted=()
if [[ "$HISTORIC_ENGINE" == "hit" || "$HISTORIC_ENGINE" == "both" ]]; then
  jid_hit=$(sbatch --parsable \
    --export=ALL,HISTORIC_HIT_TIMEOUT_S="$HISTORIC_HIT_TIMEOUT_S",HISTORIC_REPEAT="$HISTORIC_REPEAT" \
    "$CCAD/job_historic_hit.sbatch")
  echo "$jid_hit" > "${HOME}/jobs/historic_hit/jobid.txt"
  submitted+=("HIT=$jid_hit")
fi
if [[ "$HISTORIC_ENGINE" == "merge" || "$HISTORIC_ENGINE" == "both" ]]; then
  jid_merge=$(sbatch --parsable \
    --export=ALL,HISTORIC_MERGE_TIMEOUT_S="$HISTORIC_MERGE_TIMEOUT_S",HISTORIC_REPEAT="$HISTORIC_REPEAT" \
    "$CCAD/job_historic_merge.sbatch")
  echo "$jid_merge" > "${HOME}/jobs/historic_merge/jobid.txt"
  submitted+=("MERGE=$jid_merge")
fi
echo "SUBMITTED historic ${submitted[*]} ENGINE=$HISTORIC_ENGINE"
squeue -u "${USER}"
