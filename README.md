# n8n RAG on the Raspberry Pi

n8n + Postgres/pgvector in podman-compose. The LLM and embeddings come from any OpenAI-compatible endpoint (LM Studio, Abacus, Colibri...).

Lives on the Pi at `~/repos/n8n-rag`.

## Deploy / update

```sh
rsync -a --exclude .git --exclude .env ./ sam@sm-raspi5.local:~/repos/n8n-rag/
sshraspi
cd ~/repos/n8n-rag
cp -n .env.example .env   # first time only: set passwords + LLM_BASE_URL / LLM_API_KEY
podman-compose up -d
./import.sh               # loads credentials + workflows; re-run after changing LLM settings
```

Then open http://sm-raspi5.local:5678 and create the owner account (first time only).

## Use

- **Add documents**: http://sm-raspi5.local:5678/form/7f1d2c3a-0b6e-4c55-9a1e-5b2f8d4e6a10
- **Chat**: http://sm-raspi5.local:5678/webhook/3c9e8b7a-2d41-4f6a-8e0b-91c7d5a2f3e4/chat

## Changing the model

Model names are set in the **Chat model** node and in both **Embeddings** nodes. The endpoint is set in the *OpenAI-compatible endpoint* credential.
Embeddings from different models are not comparable. If you change the embedding model, empty the table and re-upload your documents:
`podman exec n8n-rag_postgres_1 psql -U n8n -d n8n -c 'TRUNCATE n8n_vectors'`

LM Studio: enable "Serve on Local Network". Put the Mac's IP in `LLM_BASE_URL` (`.local` names do not resolve inside containers), and reserve that IP in your router. Keep the embedding model loaded next to the chat model: `lms load text-embedding-nomic-embed-text-v1.5`.
