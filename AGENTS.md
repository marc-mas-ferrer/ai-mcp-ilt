# AGENTS.md

This file provides guidance to AI coding agents like Claude Code (claude.ai/code), Cursor AI, Codex, Gemini CLI, GitHub Copilot, and other AI coding assistants when working with code in this repository.

## Project Summary

Hands-on workshop teaching AI/LLM observability with Dynatrace. Attendees run a RAG chatbot in GitHub Codespaces, add OpenInference instrumentation, and analyze traces.

## Commands

```bash
# Run the sample app (from project root)
cd app && python main.py          # Serves on http://localhost:8000

# Test chat endpoint
curl -X POST http://localhost:8000/chat \
  -H "Content-Type: application/json" \
  -d '{"message": "What is Dynatrace?", "use_rag": true}'

# Install dependencies
pip install -r app/requirements.txt

# Start the OpenTelemetry Collector (Lab 1 onwards; run in its own terminal)
bash collector/run.sh

# Build docs locally
cd docs && bundle install && bundle exec jekyll serve
```

## Architecture

```
app/main.py          # FastAPI + LangChain RAG app (MAIN FILE attendees modify)
app/knowledge/       # Markdown knowledge base (one file per topic, front-matter + ## sections)
app/eval_rag.py      # Retrieval check: `python app/eval_rag.py` (offline), `--llm` for RAG on/off
app/static/          # Chat UI (marked.js for markdown, highlight.js for code)
collector/           # OpenTelemetry Collector: config.yaml, install.sh (pinned + checksum), run.sh, format_logs.py
docs/                # Jekyll GitHub Pages - lab guides (lab0-lab4)
.devcontainer/       # Codespace config (Python 3.11, Node 20)
```

### LLM client and telemetry

Chat models are Amazon Bedrock models (Nova Micro, Nova Lite, Claude Haiku 5.5) behind a LiteLLM gateway (OpenAI-compatible protocol). `ChatBedrockViaLiteLLM` (a `ChatOpenAI` subclass in `app/main.py`) makes OpenInference name LLM spans `ChatBedrockViaLiteLLM` and set `gen_ai.provider.name` to `aws.bedrock`, which it derives from `ls_provider = "amazon_bedrock"`. Create clients only through `make_chat_model()`. The intent task uses `intent_llm`; answers use the model selected per request.

### Telemetry path

From Lab 1 the app exports spans to an OpenTelemetry Collector at `http://localhost:4318` and holds no Dynatrace credential. Logs still go directly to Dynatrace from the app's log exporter. `collector/config.yaml` follows Dynatrace's OpenInference examples and must keep doing four things:

- `transform/response_model` sets `gen_ai.response.model` from `gen_ai.request.model`. OpenInference's LangChain instrumentation does not record it, and every token and cost query in Labs 2-4 groups by it.
- `transform/drop_duplicate_llm_attrs` removes `llm.*` attributes that repeat a `gen_ai.*` attribute.
- The `span_metrics` and `signal_to_metrics` connectors derive `gen_ai.client.operation.duration` and `gen_ai.client.token.usage` (delta temporality). The AI Observability app's token, latency and cost tiles read these metrics; OpenInference sends none.
- `otlp_http/dynatrace` exports to `DT_ENDPOINT` with an `Api-Token` header.

The Collector is the Dynatrace Bindplane distribution, because Dynatrace's standard Collector build lacks `signal_to_metrics`. The version is pinned in `collector/install.sh` with SHA-256 checksums; update both together. Its JSON log lines are printed as short `time LEVEL message` lines by `collector/format_logs.py`; the docs quote that format.

### RAG Pipeline Flow (`app/main.py`)

```
@chain_step: process_rag_chat()                → span "rag_chat_pipeline"
  ├── @chain_step: analyze_query_intent()      → LLM classifies query type
  ├── @retriever_step: retrieve_documents()    → select_documents(): best section → whole topic (+ related)
  ├── @chain_step: generate_context()          → Format sections + workshop environment block
  └── @chain_step: generate_response()         → Static system prompt; context sits next to the question
```

Retrieval uses `LocalHashingEmbeddings` (local, no embedding span). A topic named in the
question via a front-matter `keywords:` entry wins over the best-matching section. After
editing `app/knowledge/*.md` or the prompt, run `python app/eval_rag.py`. Keep
`RAG_SYSTEM_PROMPT` stable and free of facts; facts belong in the
knowledge files.

## Critical Configuration

| Variable | Required Value | Notes |
|----------|----------------|-------|
| `LLM_BASE_URL` | Must end with `/v1` | LiteLLM gateway |
| `LLM_CHAT_MODEL` | `amazon-nova-lite` | Default answer model. LiteLLM alias for a Bedrock model; `LLM_INTENT_MODEL` (default `amazon-nova-micro`) classifies queries, `LLM_AVAILABLE_MODELS` feeds the UI dropdown |
| `DT_ENDPOINT` | Must end with `/api/v2/otlp` | Common mistake to omit suffix. The Collector appends `/v1/traces` and `/v1/metrics`; the app's log exporter appends `/v1/logs` |

## Code Patterns

### OpenInference Decorators
```python
# `tracer` is an OpenInference tracer only after Lab 1. Before that these are no-ops.
chain_step = getattr(tracer, "chain", _no_op_decorator)
retriever_step = getattr(tracer, "retriever", _no_op_decorator)

@chain_step(name="rag_chat_pipeline")
def process_rag_chat(message: str):
    ...

@retriever_step(name="retrieve_documents")
def retrieve_documents(query: str):
    ...
```

The app must keep working without the `openinference` packages, because attendees install them in Lab 1. Never import them unconditionally outside the Lab 1 marker.

### FastAPI Lifespan (Modern Pattern)
```python
from contextlib import asynccontextmanager

@asynccontextmanager
async def lifespan(app: FastAPI):
    initialize_rag()  # Startup
    yield
    # Shutdown

app = FastAPI(lifespan=lifespan)
```

### Instrumentation Location
Attendees add code at this marker in `app/main.py`:
```python
# ╔══════════════════════════════════════════════════════════════════════════╗
# ║  🔬 LAB 1: INSTRUMENTATION SECTION                                        ║
# ╚══════════════════════════════════════════════════════════════════════════╝
# ---> ADD YOUR INSTRUMENTATION CODE HERE <---
```

## Workshop Labs Overview

| Lab | Focus | Persona Value |
|-----|-------|---------------|
| Lab 0 | Environment Setup | All |
| Lab 1 | Add Instrumentation | Developer: See your code in traces |
| Lab 2 | Explore Traces & Token Economics | Developer: Debug RAG pipeline; SRE: Cost analysis |
| Lab 3 | Dynatrace MCP + Error Investigation | Developer: Debug errors from IDE; SRE: Incident triage with MCP |
| Lab 4 | Workflow Automation | SRE: Automate a token-usage email alert |

## Error Simulation Feature

The UI has a **🐛 Simulate Errors** toggle that generates realistic RAG/LLM errors for workshop demos:

| Error Code | Exception | Simulates | Raised in (`error.stage`) |
|------------|-----------|-----------|---------------------------|
| `EMB_NULL_VECTOR` | EmbeddingServiceError | Null vector from local vectorisation | `retrieve_documents` |
| `EMB_DIMENSION_MISMATCH` | EmbeddingServiceError | Vector dimension mismatch | `retrieve_documents` |
| `CHROMA_COLLECTION_ERR` | VectorStoreConnectionError | ChromaDB connection failure | `retrieve_documents` |
| `DOC_NO_MATCHES` | DocumentRetrievalError | No relevant documents found | `retrieve_documents` |
| `RAG_CHAIN_TIMEOUT` | RAGPipelineError | LangChain execution timeout | `rag_chat_pipeline` |
| `LLM_MALFORMED_RESPONSE` | LLMResponseError | Invalid response from the LLM gateway | `generate_response` |
| `CTX_WINDOW_EXCEEDED` | ContextWindowExceededError | Token limit exceeded | `generate_response` |
| `CONTENT_FILTER_BLOCK` | LLMResponseError | Content policy violation | `generate_response` |

`choose_simulated_error()` picks the scenario when the request starts (model-call scenarios only when RAG is off, logged as `direct_model_call`), and each step calls `raise_simulated_error_if_due()` first, so the failing step's span records the exception and the error log carries its trace context. All these exceptions derive from `SimulatedWorkshopError`, which `/chat` turns into HTTP 500 without a second log. Used in Lab 3 for practising error investigation with Dynatrace MCP.

## Known Issues & Fixes

| Issue | Cause | Fix |
|-------|-------|-----|
| Chat returns "Failed to send message" on long responses | Default fetch timeout | UI has 2-min AbortController timeout |
| Edits to `app/knowledge/` or `main.py` have no effect | Auto-reload is disabled | Stop and restart the app |
| An edit to `.env` has no effect | Values exported by an old `configure.sh` in `~/.bashrc` | The app now loads `.env` with `override=True`, and `configure.sh` removes those exports; restart the app |
| No prompt caching (`gen_ai.usage.cache_read.input_tokens` is 0) | The workshop's Bedrock models report cached tokens only when a request marks a cache point; the app does not | Expected. Add explicit cache points if caching becomes a lab topic |
| `gen_ai.*` attributes missing, only `llm.*` present | `enable_genai_semconv` not set | Pass `TraceConfig(enable_genai_semconv=True)` to both `TracerProvider` and `LangChainInstrumentor().instrument()` |
| No `chroma.query` span | OpenInference has no ChromaDB instrumentation | Expected. Retrieval is covered by the `retrieve_documents` span |
| No traces, or empty token/latency/cost tiles in AI Observability | The Collector is not running | Start it with `bash collector/run.sh`; export failures are printed in the app terminal as `WARNING opentelemetry...` lines |
| Deprecation warning on startup | `@app.on_event("startup")` | Use `lifespan` context manager |

## Protected Files

Do not modify without good reason:
- `.devcontainer/` — Tested Codespace config

## Key URLs

- Workshop Guide: https://marc-mas-ferrer.github.io/ai-mcp-ilt
- Codespace: https://codespaces.new/marc-mas-ferrer/ai-mcp-ilt?quickstart=1
