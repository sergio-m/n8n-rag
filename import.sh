#!/bin/sh
# Loads credentials (from .env) and workflows into n8n, then activates them.
# Safe to re-run: imports overwrite by id.
set -eu
cd "$(dirname "$0")"
. ./.env

N8N=n8n-rag_n8n_1
PG=n8n-rag_postgres_1
WORKFLOWS="ragIngest0000001 ragChat000000001"

# --- 1. Credentials -------------------------------------------------------
# Built from .env so secrets never live in the repo. Fixed ids let the
# workflow JSON reference them and make re-imports overwrite, not duplicate.
creds=$(umask 077 && mktemp)   # holds passwords: owner-only, always cleaned up
trap 'rm -f "$creds"' EXIT
cat > "$creds" <<JSON
[
 {"id":"ragPostgres00001","name":"RAG Postgres","type":"postgres",
  "data":{"host":"postgres","port":5432,"database":"$POSTGRES_DB","user":"$POSTGRES_USER","password":"$POSTGRES_PASSWORD","ssl":"disable"}},
 {"id":"ragOpenAiCompat1","name":"OpenAI-compatible endpoint","type":"openAiApi",
  "data":{"apiKey":"$LLM_API_KEY","url":"$LLM_BASE_URL"}}
]
JSON
podman cp "$creds" $N8N:/tmp/rag-creds.json
podman exec $N8N n8n import:credentials --input=/tmp/rag-creds.json
podman exec $N8N rm /tmp/rag-creds.json

# --- 2. Workflows ---------------------------------------------------------
# /workflows is the repo's workflow folder, mounted into the container.
podman exec $N8N n8n import:workflow --separate --input=/workflows

# CLI import skips workflow_history, and activation needs a history row for
# the current versionId. $$...$$ is Postgres quoting, avoiding nested quotes.
podman exec $PG psql -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c '
  INSERT INTO workflow_history ("versionId","workflowId",authors,nodes,connections)
  SELECT "versionId", id, $$import.sh$$, nodes, connections FROM workflow_entity WHERE id LIKE $$rag%$$
  ON CONFLICT ("versionId") DO UPDATE SET nodes = EXCLUDED.nodes, connections = EXCLUDED.connections'

# --- 3. Activate ----------------------------------------------------------
for id in $WORKFLOWS; do
  podman exec $N8N n8n update:workflow --id=$id --active=true
done
podman restart $N8N >/dev/null   # CLI activation only takes effect on restart

echo "Done. Upload: http://$N8N_HOST:5678/form/7f1d2c3a-0b6e-4c55-9a1e-5b2f8d4e6a10"
echo "      Chat:   http://$N8N_HOST:5678/webhook/3c9e8b7a-2d41-4f6a-8e0b-91c7d5a2f3e4/chat"
