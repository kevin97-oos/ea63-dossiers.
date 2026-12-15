#!/usr/bin/env bash
# Lance « Contrôle des mails » et récupère la liste déchiffrée : DOSSIER/mails.json
# Usage : bash controle/lire.sh DOSSIER [JOURS]   (DOSSIER hors du dépôt)
# La clé privée est créée ici, à usage unique : elle ne quitte jamais cette machine.
set -euo pipefail
D="$1"; J="${2:-7}"; R="repos/kevin97-oos/ea63-dossiers."
mkdir -p "$D"; chmod 700 "$D"
openssl req -x509 -newkey rsa:3072 -nodes -days 2 -subj /CN=controle -keyout "$D/cle.pem" -out "$D/cert.pem" 2>/dev/null
AVANT=$(gh api "$R/actions/workflows/controle-mails.yml/runs?per_page=1" --jq '.workflow_runs[0].id // 0')
gh api -X POST "$R/actions/workflows/controle-mails.yml/dispatches" -f ref=main -f "inputs[jours]=$J" -f "inputs[certificat]=$(base64 -w0 "$D/cert.pem")"
for _ in $(seq 60); do
  sleep 10
  read -r ID ST CO < <(gh api "$R/actions/workflows/controle-mails.yml/runs?per_page=1" --jq '.workflow_runs[0]|"\(.id) \(.status) \(.conclusion)"')
  [ "$ID" != "$AVANT" ] && [ "$ST" = completed ] && break
done
echo "run $ID : $ST $CO"
[ "$CO" = success ]
JOB=$(gh api "$R/actions/runs/$ID/jobs" --jq '.jobs[0].id')
gh api "$R/actions/jobs/$JOB/logs" | tr -d '\r' | sed 's/^[^ ]* //' | sed -n '/^-----BEGIN CMS-----/,/^-----END CMS-----/p' > "$D/mails.cms"
openssl cms -decrypt -binary -inform PEM -in "$D/mails.cms" -inkey "$D/cle.pem" -out "$D/mails.json"
rm -f "$D/cle.pem"
echo "OK : $D/mails.json"
