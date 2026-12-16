#!/usr/bin/env bash
# Sends the SAME row to every clean-row-* endpoint of the project
# and prints what each one answers, so you can compare them.
#
#   bash test_all.sh '{"order_id":"A1","order_date":"2026-11-05","country":" es","product":"USB-C Hub","quantity":"2","unit_price":"39.9"}'
set -euo pipefail

ROW="${1:?Usage: bash test_all.sh '<row as JSON>'}"
REGION="${REGION:-europe-west1}"

echo "Row sent: $ROW"
echo

gcloud functions list --regions="$REGION" --filter="name~clean-row-" \
  --format="value(name.basename(),url)" | tr -d '\r' |
while read -r name url; do
  answer="$(curl -s -m 30 -X POST "$url" \
    -H "Content-Type: application/json" -d "$ROW" \
    -w '  [HTTP %{http_code}]' || echo "no answer")"
  printf '%-28s %s\n' "$name" "$answer"
done
