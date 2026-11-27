#!/usr/bin/env bash
# Bench HIT or merge on historic corpus; append CSV rows.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${OPENDEFALGSPLITTING_BIN:-$ROOT/target/release/opendefalgsplitting}"
ENGINE="${1:?engine hit|merge}"
CORPUS="${2:?corpus dir}"
OUT="${3:?output csv}"
REPEAT="${REPEAT:-1}"

if [[ ! -x "$BIN" ]]; then
  echo "missing binary: $BIN" >&2
  exit 1
fi
if [[ ! -d "$CORPUS" ]]; then
  echo "missing corpus: $CORPUS" >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT")"
if [[ ! -f "$OUT" ]]; then
  echo "engine,model,ms,result" >"$OUT"
fi

mapfile -t MODELS < <(find "$CORPUS" -name '*.model' | sort)
total=${#MODELS[@]}
done_n=0
# Resume: skip models already in CSV
declare -A SEEN=()
if [[ -f "$OUT" ]]; then
  while IFS=, read -r _eng model _rest; do
    [[ "$model" == "model" ]] && continue
    SEEN["$model"]=1
  done <"$OUT"
fi

for m in "${MODELS[@]}"; do
  if [[ -n "${SEEN[$m]:-}" ]]; then
    done_n=$((done_n + 1))
    continue
  fi
  done_n=$((done_n + 1))
  line="$("$BIN" --bench --repeat "$REPEAT" --fragment qf --engine "$ENGINE" "$m" 2>/dev/null | tail -n 1)"
  model=$(printf '%s\n' "$line" | awk -F'\t' '{print $1}')
  ms=$(printf '%s\n' "$line" | awk -F'\t' '{print $2}')
  res=$(printf '%s\n' "$line" | awk -F'\t' '{print $3}')
  echo "${ENGINE},${model},${ms},${res}" >>"$OUT"
  echo "[$ENGINE $done_n/$total] $model ${ms}ms $res"
done
echo "DONE engine=$ENGINE out=$OUT rows=$(($(wc -l <"$OUT") - 1))"
