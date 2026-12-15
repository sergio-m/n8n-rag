# n8n RAG on the Raspberry Pi

n8n + Postgres/pgvector in podman-compose. The LLM and embeddings come from any OpenAI-compatible endpoint (LM Studio, Abacus, Colibri...).

Lives on the Pi at `~/repos/n8n-rag`.

## Deploy / update

```sh
rsync -a --exclude .git --exclude .env ./ user@raspberrypi.local:~/repos/n8n-rag/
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

## How a chat question is answered

```
You type a question
      │
1. Chat (webhook)          receives the message
      │
2. Q&A Chain               asks the retriever for context
      │
3. Retriever → Embeddings  turns the question into a vector (nomic, via LM Studio)
             → PGVector    finds the 4 closest chunks in n8n_vectors
      │
4. Q&A Chain               puts the 4 chunks and the question into the prompt
      │
5. Chat model              qwen in LM Studio writes the answer
      │
Reply: { "response": "..." }
```

- Each question stands alone: there is no chat memory, so follow-ups like "and who leads it?" won't work.
- Only the 4 closest chunks are used (`topK` in the *Vector Store Retriever* node). An answer spread over more chunks can be missed.
- The prompt tells the model to say "I don't know" when the chunks don't hold the answer. To see whether retrieval or the model failed, open the run in n8n (*Executions* → *Question and Answer Chain*) and check the context it received.
- LM Studio is called twice per question, so both the embedding and the chat model must be loaded.

## Database access

Postgres has no port exposed, so connect from the Pi through the container (no password needed inside it). User and database come from `.env` (`n8n` by default):

```sh
sshraspi
podman exec -it rag-postgres psql -U n8n -d n8n
```

Useful queries (`\q` to quit):

```sql
SELECT count(*) FROM n8n_vectors;                         -- how many chunks are stored
SELECT length(text), left(text, 80) FROM n8n_vectors;     -- what each chunk contains
```

For a one-off query from your Mac: `ssh user@raspberrypi.local "podman exec rag-postgres psql -U n8n -d n8n -c 'SELECT count(*) FROM n8n_vectors'"`

## Changing the model

Model names are set in the **Chat model** node and in both **Embeddings** nodes. The endpoint is set in the *OpenAI-compatible endpoint* credential.
Embeddings from different models are not comparable. If you change the embedding model, empty the table and re-upload your documents:
`podman exec rag-postgres psql -U n8n -d n8n -c 'TRUNCATE n8n_vectors'`

LM Studio: enable "Serve on Local Network". Put the Mac's IP in `LLM_BASE_URL` (`.local` names do not resolve inside containers), and reserve that IP in your router. Keep the embedding model loaded next to the chat model: `lms load text-embedding-nomic-embed-text-v1.5`.
Both Embeddings nodes set *Encoding Format: Float*. Don't remove it: LM Studio ignores the client's default base64 request and sends plain numbers, which n8n then decodes into all-zero vectors (192 dims instead of 768).
