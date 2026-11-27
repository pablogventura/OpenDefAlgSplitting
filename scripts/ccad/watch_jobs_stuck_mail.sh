#!/usr/bin/env bash
# Watchdog: mail if own Slurm jobs are held or pending too long.
# Slurm --mail-type never fires on "stuck PENDING"; this fills that gap.
# Intended for Serafin login cron, e.g. every hour:
#   0 * * * * bash $HOME/src/OpenDefAlgSplitting/scripts/ccad/watch_jobs_stuck_mail.sh
set -euo pipefail

MAIL_TO="${MAIL_TO:-pablogventura@gmail.com}"
PENDING_HOURS="${PENDING_HOURS:-24}"
STATE_DIR="${HOME}/jobs/watch_stuck"
mkdir -p "$STATE_DIR"
STAMP="$STATE_DIR/last_alert_ids.txt"
touch "$STAMP"

# Reasons / states that mean "not going to run soon" or already held.
# Also flag plain PENDING older than PENDING_HOURS.
mapfile -t LINES < <(squeue -u "${USER}" -h -o "%i|%j|%T|%r|%V" 2>/dev/null || true)
if [[ ${#LINES[@]} -eq 0 ]]; then
  exit 0
fi

now_epoch=$(date +%s)
alerts=()
alert_ids=()

for line in "${LINES[@]}"; do
  IFS='|' read -r jid name state reason submit <<<"$line"
  [[ -z "$jid" ]] && continue
  reason_l=$(printf '%s' "$reason" | tr '[:upper:]' '[:lower:]')
  stuck=0
  note=""

  if [[ "$state" == "PENDING" ]] && printf '%s' "$reason_l" | grep -Eq 'held|requeued|assoc|qosp|max|dependency|reqnode|down|drain|invalid|env'; then
    stuck=1
    note="held_or_blocked reason=${reason}"
  fi

  if [[ "$state" == "PENDING" && "$stuck" -eq 0 && -n "$submit" && "$submit" != "N/A" ]]; then
    # %V is submit time; parse with date if possible
    sub_epoch=$(date -d "$submit" +%s 2>/dev/null || echo "")
    if [[ -n "$sub_epoch" ]]; then
      age_h=$(( (now_epoch - sub_epoch) / 3600 ))
      if (( age_h >= PENDING_HOURS )); then
        stuck=1
        note="pending_too_long age_h=${age_h} reason=${reason}"
      fi
    fi
  fi

  if [[ "$stuck" -eq 1 ]]; then
    if grep -qx "$jid" "$STAMP" 2>/dev/null; then
      continue
    fi
    alerts+=("${jid} ${name} ${state} ${note}")
    alert_ids+=("$jid")
  fi
done

if [[ ${#alerts[@]} -eq 0 ]]; then
  # Drop IDs that left the queue so they can alert again if resubmitted
  tmp=$(mktemp)
  while read -r old; do
    [[ -z "$old" ]] && continue
    squeue -j "$old" -h >/dev/null 2>&1 && echo "$old" >>"$tmp"
  done < "$STAMP"
  mv -f "$tmp" "$STAMP"
  exit 0
fi

body=$(printf '%s\n' "${alerts[@]}")
subj="[serafin] stuck/held jobs for ${USER}"
if command -v mail >/dev/null 2>&1; then
  printf '%s\n' "$body" | mail -s "$subj" "$MAIL_TO" || true
elif command -v mailx >/dev/null 2>&1; then
  printf '%s\n' "$body" | mailx -s "$subj" "$MAIL_TO" || true
else
  echo "WARN: no mail/mailx; would have sent:" >&2
  echo "$subj" >&2
  echo "$body" >&2
fi

{
  cat "$STAMP"
  printf '%s\n' "${alert_ids[@]}"
} | sort -u > "${STAMP}.new"
mv -f "${STAMP}.new" "$STAMP"
echo "alerted ${#alert_ids[@]} jobs -> $MAIL_TO"
