# Backend API quick tests

Set host (LAN IP of the machine running Flask, port 5005):

```bash
export HOST=http://192.168.1.10:5005
```

Optional: if `API_SECRET` is set on the server:

```bash
export HDR=( -H "X-API-Key: your-secret" )
```

Optional: send an OpenAI key per request (same as the mobile app’s **X-OpenAI-Key** header) so the server does not need `OPENAI_API_KEY` in the environment:

```bash
export OPENAI_HDR=( -H "X-OpenAI-Key: sk-your-key" )
```

Health (no auth key required by default):

```bash
curl -sS "${HOST}/health" | jq .
```

Predict (replace `image.png` with a real file; body is JSON with base64):

```bash
B64=$(base64 -i image.png | tr -d '\n')
curl -sS "${HOST}/predict" "${HDR[@]}" \
  -H "Content-Type: application/json" \
  -d "{\"image\":\"$B64\"}" | jq .
```

Diagnosis report (use prediction JSON from the previous response). For optional LLM narrative, include `X-OpenAI-Key` or set `OPENAI_API_KEY` on the server:

```bash
curl -sS "${HOST}/diagnosis-report" "${HDR[@]}" "${OPENAI_HDR[@]}" \
  -H "Content-Type: application/json" \
  -d '{"prediction":{"prediction":"Normal","probability":0.92,"is_ood":false,"details":"","distance":0}}' | jq .
```

Chat: requires `OPENAI_API_KEY` on the server **or** `X-OpenAI-Key` on the request:

```bash
curl -sS "${HOST}/chat" "${HDR[@]}" "${OPENAI_HDR[@]}" \
  -H "Content-Type: application/json" \
  -d '{"message":"Hello"}' | jq .
```
