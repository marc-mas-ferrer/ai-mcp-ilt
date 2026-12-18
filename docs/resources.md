---
layout: default
title: Resources
nav_order: 7
---

# Workshop Resources

Use this page as a reference for the technologies, configuration, DQL queries, and troubleshooting commands used throughout the workshop.

---

## Official Documentation

### Dynatrace

| Resource | Link |
|---|---|
| Dynatrace documentation | [docs.dynatrace.com](https://docs.dynatrace.com) |
| AI Observability overview | [Send AI Observability data to Dynatrace](https://docs.dynatrace.com/latest/observe/get-started) |
| OpenInference getting started | [Get started with OpenInference](https://docs.dynatrace.com/latest/observe/get-started/openinference) |
| OpenLLMetry end of support | [End-of-support notice](https://docs.dynatrace.com/latest/news/end-of-life-announcements#openllmetry) |
| OpenTelemetry and Dynatrace | [OpenTelemetry ingestion](https://docs.dynatrace.com/docs/ingest-from/opentelemetry) |
| OpenTelemetry troubleshooting | [Troubleshoot OTel ingestion](https://docs.dynatrace.com/docs/ingest-from/opentelemetry/troubleshooting) |
| Dynatrace Query Language | [DQL documentation](https://docs.dynatrace.com/docs/discover-dynatrace/references/dynatrace-query-language) |
| Grail lookup data | [Lookup data in Grail](https://docs.dynatrace.com/docs/platform/grail/lookup-data) |
| Dynatrace MCP server | [Dynatrace MCP](https://docs.dynatrace.com/docs/dynatrace-intelligence/dynatrace-mcp) |
| Dynatrace Workflows | [Workflow automation](https://docs.dynatrace.com/docs/analyze-explore-automate/workflows) |

### OpenInference and OpenTelemetry

| Resource | Link |
|---|---|
| OpenInference repository | [Arize-ai/openinference](https://github.com/Arize-ai/openinference) |
| OpenInference documentation | [openinf.dev](https://openinf.dev/) |
| OpenTelemetry Collector | [Collector documentation](https://opentelemetry.io/docs/collector/) |
| Dynatrace Bindplane Collector | [Dynatrace Bindplane distribution](https://docs.dynatrace.com/latest/ingest/bindplane) |
| Dynatrace OpenInference examples | [Amazon Bedrock with OpenInference](https://github.com/dynatrace-oss/dynatrace-ai-agent-instrumentation-examples/tree/main/aws-bedrock/openinference) |
| OpenTelemetry Python | [OTel Python](https://opentelemetry.io/docs/languages/python/) |
| OTLP specification | [OTLP spec](https://opentelemetry.io/docs/specs/otlp/) |
| GenAI semantic conventions | [GenAI conventions](https://opentelemetry.io/docs/specs/semconv/gen-ai/) |

### Workshop technologies

| Technology | Purpose | Link |
|---|---|---|
| Amazon Bedrock | Hosts the workshop models | [AWS Bedrock docs](https://docs.aws.amazon.com/bedrock/) |
| Amazon Nova | Amazon language models used by the workshop | [Amazon Nova docs](https://docs.aws.amazon.com/nova/) |
| Claude Haiku | Anthropic language model used by the workshop, served by Bedrock | [Models overview](https://platform.claude.com/docs/en/about-claude/models/overview) |
| LiteLLM | OpenAI-compatible gateway to Bedrock | [LiteLLM docs](https://docs.litellm.ai/) |
| LangChain | Application orchestration | [LangChain docs](https://docs.langchain.com/) |
| ChromaDB | Local vector store | [Chroma docs](https://docs.trychroma.com/) |
| GitHub Codespaces | Attendee development environment | [Codespaces docs](https://docs.github.com/en/codespaces) |

---

## Workshop Architecture

```text
Attendee browser
    │
    ▼
GitHub Codespace
    │
    ├── FastAPI application
    ├── LangChain RAG pipeline
    ├── Local deterministic vectoriser (384 dimensions, in-process)
    ├── Local ChromaDB vector store (in memory)
    ├── OpenTelemetry logging ──────────────────► Dynatrace (logs)
    ├── FastAPI and OpenInference instrumentation (added in Lab 1)
    │        │
    │        └── OTLP traces ──► OpenTelemetry Collector (localhost:4318, added in Lab 1)
    │                                   │
    │                                   └── traces and derived metrics ──► Dynatrace
    │
    └── Chat requests ──────────────────────────► LiteLLM gateway
                                                │
                                                ▼
                                      Amazon Bedrock
                                      Nova Micro / Lite, Claude Haiku 5.5
```

Retrieval vectors are generated in-process, so only chat requests leave the Codespace for the model gateway. There is no embedding-model API call and no embedding token cost.

---

## Workshop Configuration Reference

### Required environment variables

The root `.env` file uses:

```bash
# Attendee identity, written by configure.sh
ATTENDEE_ID=your-workshop-id

# LiteLLM gateway
LLM_BASE_URL=http://INSTRUCTOR_PROVIDED_HOST:4000/v1
LLM_API_KEY=sk-workshop-INSTRUCTOR_PROVIDED_VALUE
LLM_CHAT_MODEL=amazon-nova-lite

# Dynatrace OTLP ingestion
DT_ENDPOINT=https://YOUR_ENV.live.dynatrace.com/api/v2/otlp
DT_API_TOKEN=dt0c01.INSTRUCTOR_PROVIDED_VALUE

# Dynatrace MCP
DT_MCP_BEARER_TOKEN=dt0s16.INSTRUCTOR_PROVIDED_VALUE
```

Do not commit `.env` or copy token values into documentation.

### Common commands

```bash
# Apply your personalised configuration (the attendee ID is required)
bash .devcontainer/configure.sh --attendee-id=YOUR_WORKSHOP_ID

# Start the OpenTelemetry Collector (Lab 1 onwards, in its own terminal)
bash collector/run.sh

# Start the application
python app/main.py

# Validate the application syntax
python -m py_compile app/main.py
```

After running `configure.sh`, reload VS Code with **Developer: Reload Window**.

---

## Dynatrace Instrumentation Reference

Start the OpenTelemetry Collector in its own terminal:

```bash
bash collector/run.sh
```

Then add this to `app/main.py`, at the Lab 1 marker:

```python
import os

from openinference.instrumentation import TraceConfig, TracerProvider
from openinference.instrumentation.langchain import LangChainInstrumentor
from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace.export import BatchSpanProcessor

# The service name identifies your application in Dynatrace
ATTENDEE_ID = os.getenv("ATTENDEE_ID", "workshop-attendee")
SERVICE_NAME = f"ai-chat-service-{ATTENDEE_ID}"

# The OpenTelemetry Collector (started with: bash collector/run.sh)
COLLECTOR_ENDPOINT = "http://localhost:4318"

# Record the gen_ai.* attributes that Dynatrace AI Observability reads
trace_config = TraceConfig(enable_genai_semconv=True)

tracer_provider = TracerProvider(
    resource=Resource.create({"service.name": SERVICE_NAME}),
    config=trace_config,
)

# Send the spans to the Collector, which forwards them to Dynatrace
span_exporter = OTLPSpanExporter(endpoint=f"{COLLECTOR_ENDPOINT}/v1/traces")
tracer_provider.add_span_processor(BatchSpanProcessor(span_exporter))
trace.set_tracer_provider(tracer_provider)

# Create a span for every LangChain model call
LangChainInstrumentor().instrument(
    tracer_provider=tracer_provider,
    config=trace_config,
)

print("OpenInference initialised")
print(f"   Service: {SERVICE_NAME}")
print(f"   Sending spans to the Collector at {COLLECTOR_ENDPOINT}")
```

| Item | Value |
|---|---|
| Service name | `ai-chat-service-{YOUR_ATTENDEE_ID}` |
| Application trace endpoint | `http://localhost:4318/v1/traces`, the OpenTelemetry Collector |
| Collector configuration | `collector/config.yaml` |
| Dynatrace OTLP endpoint | `DT_ENDPOINT` must end with `/api/v2/otlp`; the Collector adds `/v1/traces` and `/v1/metrics` |
| GenAI attributes | `enable_genai_semconv=True`, so spans carry the `gen_ai.*` attributes that Dynatrace reads |
| Ingest authentication | `Authorization: Api-Token dt0c01...`, sent by the Collector and the log exporter |
| MCP authentication | `Bearer dt0s16...`, a separate credential |

Logging is configured in the repository and runs before Lab 1. The OpenInference setup above is what adds traces and AI-specific telemetry.

### What the Collector does

| Step | Purpose |
|---|---|
| Sets `gen_ai.response.model` from `gen_ai.request.model` | OpenInference's LangChain instrumentation does not record the response model |
| Removes `llm.*` attributes that repeat a `gen_ai.*` attribute | Each prompt, answer and token count is stored once |
| Derives `gen_ai.client.token.usage` and `gen_ai.client.operation.duration` | OpenInference sends spans only; the AI Observability app charts these metrics |
| Sends spans and metrics to `DT_ENDPOINT` with the access token | The application holds no Dynatrace credential |

The workshop uses version v1.5.1 of the Dynatrace Bindplane distribution of the Collector, because it includes the connectors that derive the metrics. `collector/install.sh` downloads it and checks its published checksum.

---

## Model and Retrieval Reference

| Component | Workshop configuration |
|---|---|
| Models | See the model table below |
| Retrieval vectoriser | Local deterministic hashing, 384 dimensions |
| Vector store | ChromaDB, in memory |
| Chunk size and overlap | Sections split at 1,500 characters, 150 overlap |
| Retrieved context | Best-matching topic (all its sections) plus up to 2 related sections |
| LLM calls per RAG request | 2 (intent classification on `amazon-nova-micro`, response generation on the selected model) |

### Models

| Model alias (`gen_ai.request.model`) | Amazon Bedrock model | Used for | Input / output price per 1M tokens |
|---|---|---|---|
| `amazon-nova-micro` | Amazon Nova Micro | Intent classification (always); selectable | $0.035 / $0.14 |
| `amazon-nova-lite` | Amazon Nova Lite | Default answer model | $0.06 / $0.24 |
| `claude-haiku-5-5` | Claude Haiku 5.5 | Selectable | $0.11 / $0.55 |

| LiteLLM alias | Bedrock inference profile |
|---|---|
| `amazon-nova-micro` | `us.amazon.nova-micro-v1:0` |
| `amazon-nova-lite` | `us.amazon.nova-lite-v1:0` |
| `claude-haiku-5-5` | `us.anthropic.claude-haiku-5-5` |

Spans record the LiteLLM alias in `gen_ai.request.model` and `gen_ai.response.model`, never the Bedrock inference profile. LLM spans are named `ChatBedrockViaLiteLLM` and carry `gen_ai.provider.name = aws.bedrock`. The client speaks the OpenAI chat-completions protocol to LiteLLM, which translates it for Amazon Bedrock.

---

## Grail Lookup Tables

### Model pricing

```dql
load "/lookups/ai/llm/model-costs"
```

Fields: `model`, `input_cost_per_million_usd`, `output_cost_per_million_usd`

### Model token limits

```dql
load "/lookups/ai/llm/model-max-tokens"
```

Fields: `model`, `max_input_tokens`, `max_output_tokens`

---

## Useful DQL Queries

Replace `{YOUR_ATTENDEE_ID}` with your attendee ID before running the queries.

### Recent spans

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| fields start_time, trace.id, span.id, span.name, duration
| sort start_time desc
| limit 100
```

### Span distribution

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| summarize span_count = count(), by: {span.name}
| sort span_count desc
```

### Model usage distribution

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.response.model)
| summarize request_count = count(), by: {gen_ai.response.model}
| sort request_count desc
```

### Token usage by model

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| summarize {
    total_input_tokens = sum(gen_ai.usage.input_tokens),
    total_output_tokens = sum(gen_ai.usage.output_tokens),
    avg_input_tokens = avg(gen_ai.usage.input_tokens),
    avg_output_tokens = avg(gen_ai.usage.output_tokens),
    request_count = count()
  }, by: {gen_ai.response.model}
| fieldsAdd total_tokens = total_input_tokens + total_output_tokens
| sort total_tokens desc
```

### Token utilisation against model limits

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| summarize {
    total_input_tokens = sum(gen_ai.usage.input_tokens),
    total_output_tokens = sum(gen_ai.usage.output_tokens),
    avg_input_tokens = avg(gen_ai.usage.input_tokens),
    avg_output_tokens = avg(gen_ai.usage.output_tokens),
    request_count = count()
  }, by: {gen_ai.response.model}
| fieldsAdd total_tokens = total_input_tokens + total_output_tokens
| lookup [load "/lookups/ai/llm/model-max-tokens"],
    sourceField:gen_ai.response.model,
    lookupField:model,
    prefix:"limits."
| filter isNotNull(limits.model)
| fieldsAdd input_token_usage_percent = 100.0 * avg_input_tokens / limits.max_input_tokens
| fieldsAdd output_token_usage_percent = 100.0 * avg_output_tokens / limits.max_output_tokens
| fields gen_ai.response.model, request_count, total_input_tokens, total_output_tokens,
         total_tokens, avg_input_tokens, avg_output_tokens,
         input_token_usage_percent, output_token_usage_percent
| sort total_tokens desc
```

### Estimated model cost

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| summarize {
    total_input_tokens = sum(gen_ai.usage.input_tokens),
    total_output_tokens = sum(gen_ai.usage.output_tokens),
    request_count = count()
  }, by: {gen_ai.response.model}
| fieldsAdd total_tokens = total_input_tokens + total_output_tokens
| lookup [load "/lookups/ai/llm/model-costs"],
    sourceField:gen_ai.response.model,
    lookupField:model,
    prefix:"pricing."
| filter isNotNull(pricing.model)
| fieldsAdd estimated_cost_usd = (
      total_input_tokens * pricing.input_cost_per_million_usd
    + total_output_tokens * pricing.output_cost_per_million_usd
  ) / 1000000.0
| fields gen_ai.response.model, request_count, total_input_tokens,
         total_output_tokens, total_tokens, estimated_cost_usd
| sort estimated_cost_usd desc
```

### LLM latency by operation

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.response.model)
| summarize {
    request_count = count(),
    avg_duration = avg(duration),
    p50_duration = percentile(duration, 50),
    p95_duration = percentile(duration, 95),
    max_duration = max(duration)
  }, by: {span.name, gen_ai.response.model}
| sort avg_duration desc
```

### Requests with the largest prompts

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| fields start_time, trace.id, span.name, gen_ai.response.model,
         gen_ai.usage.input_tokens, gen_ai.usage.output_tokens, duration
| sort gen_ai.usage.input_tokens desc
| limit 20
```

### Token usage over time

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| makeTimeseries {
    total_input_tokens = sum(gen_ai.usage.input_tokens),
    total_output_tokens = sum(gen_ai.usage.output_tokens),
    request_count = count()
  }, interval: 1m
```

### Simulated error logs

```dql
fetch logs
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter error.simulated == "true"
| fields timestamp, error.code, error.message, error.stage,
         attendee.id, trace_id, span_id
| sort timestamp desc
```

### Simulated error distribution

```dql
fetch logs
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter error.simulated == "true"
| summarize error_count = count(), by: {error.code}
| sort error_count desc
```

### Simulated error codes

The application selects one of these at random on each request while **Simulate Errors** is enabled:

| Error code | Simulated condition | Step that fails (`error.stage`) |
|---|---|---|
| `EMB_NULL_VECTOR` | Local vectorisation returned a null vector | `retrieve_documents` |
| `EMB_DIMENSION_MISMATCH` | Vector dimension mismatch, 384 expected and 0 received | `retrieve_documents` |
| `CHROMA_COLLECTION_ERR` | ChromaDB collection not found or corrupted | `retrieve_documents` |
| `DOC_NO_MATCHES` | Vector search returned no relevant documents | `retrieve_documents` |
| `RAG_CHAIN_TIMEOUT` | The RAG pipeline exceeded the simulated timeout | `rag_chat_pipeline` |
| `LLM_MALFORMED_RESPONSE` | The LLM gateway returned a malformed response | `generate_response` |
| `CTX_WINDOW_EXCEEDED` | The request exceeded the simulated context limit | `generate_response` |
| `CONTENT_FILTER_BLOCK` | The response was blocked by a simulated policy check | `generate_response` |

With RAG disabled, only the last three can occur, with `error.stage` set to `direct_model_call`. Their log records point at the `POST /chat` span, because no pipeline step runs.

---

## Workshop Credentials and Permissions

The workshop uses two different Dynatrace tokens, and they are not interchangeable.

### OTLP ingest token

| Value | Purpose |
|---|---|
| Environment variable | `DT_API_TOKEN` |
| Prefix | `dt0c01.` |
| Authentication | `Api-Token` |
| Used by | The OpenTelemetry Collector (traces and metrics) and the application's log exporter (logs) |

The workshop sends traces, metrics and logs, so a Classic access token needs the `openTelemetryTrace.ingest`, `metrics.ingest` and `logs.ingest` scopes. Dynatrace also accepts a platform token with the `openpipeline:traces:ingest`, `openpipeline:metrics:ingest` and `openpipeline:logs:ingest` scopes, but that token uses the `Bearer` scheme, so the Collector configuration and the log exporter would have to change. See [Get started with OpenInference](https://docs.dynatrace.com/latest/observe/get-started/openinference).

### MCP platform token

| Value | Purpose |
|---|---|
| Environment variable | `DT_MCP_BEARER_TOKEN` |
| Prefix | `dt0s16.` |
| Authentication | `Bearer` |
| Used by | `.mcp.json` |

The MCP server tools each require their own scopes. The Data Analysis Agent needs `storage:buckets:read` plus a read scope for each data type you query, such as `storage:logs:read`. The Davis CoPilot tools need `davis-copilot:nl2dql:execute`, `davis-copilot:dql2nl:execute` and `davis-copilot:conversations:execute`. See the [Dynatrace MCP server documentation](https://docs.dynatrace.com/docs/dynatrace-intelligence/dynatrace-mcp).

> `configure.sh` writes your MCP token directly into `.mcp.json`. That file contains a live credential after Lab 0. Do not commit it or share its contents.

---

## Verification Commands

### Confirm the values in .env without printing secrets

The application and the Collector read `.env` directly. This checks that every value is filled in:

```bash
for variable in \
  ATTENDEE_ID \
  LLM_BASE_URL \
  LLM_API_KEY \
  LLM_CHAT_MODEL \
  DT_ENDPOINT \
  DT_API_TOKEN \
  DT_MCP_BEARER_TOKEN
do
  if grep -Eq "^${variable}=.+" .env && ! grep -q "^${variable}=PASTE_HERE" .env; then
    echo "OK: $variable is configured"
  else
    echo "MISSING: $variable"
  fi
done
```

### Confirm OpenInference is available

```bash
python -c "from openinference.instrumentation.langchain import LangChainInstrumentor; print('OpenInference available')"
```

### Test the local application

With the application running:

```bash
curl -s http://localhost:8000/health
```

```bash
curl -s http://localhost:8000/info
```

### Test the chat endpoint

```bash
curl -s http://localhost:8000/chat \
  -H "Content-Type: application/json" \
  -d '{
    "message": "How does this chatbot work?",
    "use_rag": true,
    "simulate_errors": false
  }'
```

---

## Common Issues

### The application cannot reach the LLM gateway

Check that `LLM_BASE_URL` ends with `/v1`, `LLM_API_KEY` matches the instructor-provided key, `LLM_CHAT_MODEL` is a model alias from the table above (for example `amazon-nova-lite`), and that no placeholder value such as `INSTRUCTOR_GATEWAY` or `PASTE_HERE` remains in `.env`.

### LiteLLM returns `No connected db`

For this workshop setup, this usually means the supplied `LLM_API_KEY` does not match the gateway key.

Copy the key again into `.env` and restart the application. It reads `.env` each time it starts.

### No traces appear

Traces only appear after Lab 1. Check that both `openinference` packages are installed, the application printed `OpenInference initialised` at startup, the Collector is running in its own terminal without `ERROR` lines, `DT_ENDPOINT` ends with `/api/v2/otlp`, the application processed recent requests, and the Dynatrace timeframe includes them.

Logs arrive before Lab 1, because log export is configured in the repository. Spans, including the HTTP spans, do not: they need the tracer provider and the Collector that you add in Lab 1.

### Lookup queries return no records

A lookup that finds no match does not error. The `filter isNotNull(...)` line removes the unmatched rows, leaving an empty result.

Compare the observed model value with the lookup:

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.response.model)
| summarize request_count = count(), by: {gen_ai.response.model}
```

```dql
load "/lookups/ai/llm/model-costs"
```

The observed value must exist in the lookup's `model` field.

### No embedding span appears

This is expected. Retrieval vectors are generated in-process by a deterministic hashing function, not by a trained embedding model, so nothing is sent to a hosted embedding endpoint.

Look for the `retrieve_documents` span instead.

### Dynatrace MCP does not appear in Copilot

1. `.mcp.json` exists and contains valid JSON.
2. The `Authorization` header contains a token beginning with `dt0s16.`, not an unreplaced placeholder.
3. `configure.sh --attendee-id=YOUR_WORKSHOP_ID` completed successfully.
4. VS Code was reloaded.
5. Copilot Chat is in Agent mode and the Dynatrace MCP tools are enabled.

---

## Where to Go Next

The workshop covers one instrumentation path and one automation pattern. These are the natural next steps.

### dtctl, the Dynatrace CLI

[dtctl](https://github.com/Dynatrace/dtctl) is the open-source, kubectl-style CLI for the Dynatrace platform, built for both engineers and AI agents. It is directly relevant to what you built in this workshop: it manages lookup tables, workflows, dashboards, notebooks and DQL queries from the terminal.

```bash
brew install dynatrace-oss/tap/dtctl
dtctl auth login --context my-env --environment "https://abc12345.apps.dynatrace.com"
dtctl doctor
```

```bash
dtctl query "fetch spans | limit 10"
dtctl get workflows --mine
dtctl apply -f workflow.yaml
dtctl exec copilot nl2dql "error logs from last hour"
```

The `apply` command is idempotent, so you can keep workflow and dashboard definitions in version control and push changes from CI/CD. That turns the Lab 4 workflow into something reviewable in a pull request rather than clicked together in a UI. See the [Quick Start guide](https://github.com/Dynatrace/dtctl/blob/main/docs/QUICK_START.md).

> dtctl is under active development: some commands and flags are still marked experimental.

### Zero-code AI observability with OneAgent

In Lab 1 you instrumented the application by hand. Dynatrace OneAgent can capture AI telemetry with no code changes at all, which is usually the faster path for existing workloads. See [Send AI Observability data to Dynatrace](https://docs.dynatrace.com/latest/observe/get-started).

### Other instrumentation options

Dynatrace ingests `gen_ai.*` telemetry from OpenInference, plain OpenTelemetry and OneAgent, and presents them in the same experience.

If your team already uses OpenLLMetry, plan a move to OpenInference. Dynatrace still ingests OpenLLMetry traces, but support ends on January 31, 2027. The open-source [`dt-setup-openinference-migration`](https://github.com/Dynatrace/dynatrace-for-ai/blob/main/skills/dt-setup-openinference-migration/SKILL.md) skill guides an AI coding agent through the change.

### Evaluate AI quality, not just cost and latency

This workshop measured tokens, latency and cost. It did not measure whether the answers were any good. Dynatrace recommends [Arize AX](https://arize.com/docs/ax) for evaluating response quality, including LLM-as-a-judge scoring. The earlier `dt-evals` CLI and the **Evaluations** tab in the AI Observability app are being retired. See [Evaluating agent response quality](https://docs.dynatrace.com/latest/observe/ai-observability-for-generative-ai).

### Multi-agent systems

If your application grows into multiple agents calling each other, Smartscape maps the agent topology, including which models and tools each agent depends on. See [AI Observability on Dynatrace Hub](https://www.dynatrace.com/hub/detail/ai-and-llm-observability/).

### Extend the workshop workflow

The Lab 4 workflow evaluates one threshold. Practical extensions include SLOs on model latency or error rate, alerting on average prompt size rather than raw token volume, and a scheduled report that combines usage with cost.

---

## Further Learning

- [Dynatrace University](https://university.dynatrace.com/)
- [Dynatrace Community](https://community.dynatrace.com/)
- [Dynatrace Developer](https://developer.dynatrace.com/)
- [Dynatrace on GitHub](https://github.com/Dynatrace)
- [OpenTelemetry GenAI semantic conventions](https://opentelemetry.io/docs/specs/semconv/gen-ai/)

### Workshop repository

- [Workshop repository](https://github.com/marc-mas-ferrer/ai-mcp-ilt)
- [Launch the workshop Codespace](https://codespaces.new/marc-mas-ferrer/ai-mcp-ilt?quickstart=1)
- [Workshop guide](https://marc-mas-ferrer.github.io/ai-mcp-ilt/)

---

## Getting Help

**During the workshop**, ask the instructor or use the workshop communication channel. Include the visible error message, but never share token values.

**After the workshop**, use the [Dynatrace Community](https://community.dynatrace.com/) or [Dynatrace Support](https://support.dynatrace.com/).

---

<div class="lab-nav">
  <a href="lab4-automation">← Lab 4: Automation</a>
  <a href="./">Back to Home →</a>
</div>
