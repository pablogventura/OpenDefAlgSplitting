#!/usr/bin/env bash
# Sync local tree to Serafin and submit historic HIT+merge jobs (|U| up to 256).
set -euo pipefail
LOCAL_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
REMOTE="pventura@serafin.ccad.unc.edu.ar"
REMOTE_ROOT='~/src/OpenDefAlgSplitting'
export HISTORIC_ENGINE="${HISTORIC_ENGINE:-both}"

echo "Generating historic corpus locally (incl. |U|=256)..."
python3 "$LOCAL_ROOT/scripts/generate_historic_corpus.py" \
  --manifest "$LOCAL_ROOT/benches/scale/manifest_historic.json" \
  --out "$LOCAL_ROOT/benches/scale/corpus_historic"

n_local=$(find "$LOCAL_ROOT/benches/scale/corpus_historic/full" -name '*.model' | wc -l)
echo "local corpus models=$n_local"

rsync -az --delete \
  --exclude 'target/' --exclude '.git/' \
  --exclude 'oracles/OpenDefAlgMerging/venv/' \
  --exclude 'oracles/OpenDefAlgMerging/OpenDefAlgMerging_Running_Example.ipynb' \
  -e 'ssh -o BatchMode=yes' \
  "$LOCAL_ROOT/" \
  "${REMOTE}:${REMOTE_ROOT}/"

ssh -o BatchMode=yes "$REMOTE" \
  "export HISTORIC_ENGINE='$HISTORIC_ENGINE' \
   HISTORIC_HIT_TIMEOUT_S='${HISTORIC_HIT_TIMEOUT_S:-3600}' \
   HISTORIC_MERGE_TIMEOUT_S='${HISTORIC_MERGE_TIMEOUT_S:-3600}' \
   HISTORIC_REPEAT='${HISTORIC_REPEAT:-1}'; \
   bash ${REMOTE_ROOT}/scripts/ccad/submit_historic.sh"
