---
layout: default
title: Lab 1 - AI Instrumentation
nav_order: 3
---

# Lab 1: Instrumenting an AI Application with OpenInference

**Duration:** ~20 minutes

In this lab, you will add OpenInference instrumentation to the sample RAG application and send its AI traces to Dynatrace through an OpenTelemetry Collector.

```text
app/main.py (OpenInference)  ──►  OpenTelemetry Collector (localhost:4318)  ──►  Dynatrace
```

This is how Dynatrace recommends running OpenInference in production: the application sends its spans to a Collector, and the Collector holds the Dynatrace credentials and prepares the data for Dynatrace.

The application already sends logs to Dynatrace. This is configured in the repository. What is missing is the AI telemetry: prompts, completions, token usage, and the structure of the RAG pipeline. That is what you add here.

## Learning Objectives

By the end of this lab, you will be able to:

- Explain how OpenInference extends OpenTelemetry for AI applications
- Add OpenInference instrumentation to a Python application
- Run an OpenTelemetry Collector that forwards traces and metrics to Dynatrace
- Explain what the Collector adds to the data before Dynatrace receives it
- Generate traces from RAG and direct LLM requests
- Confirm that your traces arrive in Dynatrace

> **Seen an earlier version of this workshop?** It used OpenLLMetry (the Traceloop SDK). Dynatrace ends support for OpenLLMetry on January 31, 2027 and recommends OpenInference instead. See the [end-of-support notice](https://docs.dynatrace.com/latest/news/end-of-life-announcements#openllmetry).

---

## Step 1: Enable the OpenInference Dependencies

### 1.1 Edit requirements.txt

In the VS Code Explorer, open `app/requirements.txt` and find this section:

```text
# OpenInference instrumentation
# Attendees uncomment these two dependencies during Lab 1
# openinference-instrumentation==0.1.86
# openinference-instrumentation-langchain==0.1.93
```

Remove the `#` from the two `openinference` lines only:

```text
openinference-instrumentation==0.1.86
openinference-instrumentation-langchain==0.1.93
```

Codespaces saves the file automatically.

> **Leave the other packages alone.** The OpenTelemetry packages above this section are already enabled, because they power the log export that is running today. Do not comment them out, change their versions, or add extra OpenTelemetry packages. Use the versions already written in the file.

### 1.2 Install the dependencies

From the repository root, run:

```bash
pip install -r app/requirements.txt
```

This installs OpenInference while keeping the rest of the application dependencies consistent.

### 1.3 Verify the installation

Run:

```bash
python -c "from openinference.instrumentation.langchain import LangChainInstrumentor; print('OpenInference is installed')"
```

Expected result:

```text
OpenInference is installed
```

---

## Step 2: Start the OpenTelemetry Collector

The Collector runs in its own terminal, next to the application.

### 2.1 Open a second terminal

Select the **+** button in the terminal panel. Use this new terminal only for the Collector.

### 2.2 Start the Collector

From the repository root, run:

```bash
bash collector/run.sh
```

The Codespace downloaded the Collector during setup. If that download did not complete, this command downloads it now, which takes a moment.

### 2.3 Check the startup output

You should see:

```text
==============================================================
 OpenTelemetry Collector
==============================================================
 Receives from: http://localhost:4318 (this Codespace only)
 Sends to:      https://YOUR_ENV.live.dynatrace.com/api/v2/otlp

 Leave this terminal open. Press Ctrl+C to stop the Collector.
==============================================================
```

followed by a few lines of Collector log output, each with a time, a level and a message. The Collector is ready when this line appears:

```text
12:01:06 INFO  Everything is ready. Begin running and processing data.
```

**Leave this terminal open** for the rest of the workshop. If you close it, the Collector stops and your traces stop reaching Dynatrace.

---

## Step 3: Add Dynatrace Instrumentation

Return to the first terminal for the rest of this lab.

### 3.1 Open the application

Open `app/main.py`.

### 3.2 Find the instrumentation marker

Near the top of the file, find:

```python
# ╔══════════════════════════════════════════════════════════════════════════╗
# ║  🔬 LAB 1: INSTRUMENTATION SECTION                                        ║
# ║                                                                           ║
# ║  TODO: Add OpenInference instrumentation for Dynatrace here               ║
# ║  Follow the instructions in the workshop guide to add the                 ║
# ║  OpenInference initialization code below this comment block.              ║
# ║                                                                           ║
# ╚══════════════════════════════════════════════════════════════════════════╝

# ---> ADD YOUR INSTRUMENTATION CODE HERE <---
```

### 3.3 Replace the marker

Replace only this line:

```python
# ---> ADD YOUR INSTRUMENTATION CODE HERE <---
```

with:

```python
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

Codespaces saves the file automatically.

> **Position matters.** Add this code where the marker was, which is after `load_dotenv()` has run. Do not move it to the very top of the file, or the environment configuration will not be loaded yet.

---

## Step 4: Understand What You Added

Five things in that setup are worth understanding before you continue.

**The service name makes your telemetry findable.** `ATTENDEE_ID` comes from the `.env` file you configured in Lab 0, and it is used to build the service name:

```text
ai-chat-service-{YOUR_ATTENDEE_ID}
```

Every attendee sends data to the same Dynatrace environment, so this is how you filter for your own traces in Lab 2.

**The application holds no Dynatrace credential.** It sends its spans to the Collector on `localhost:4318`, which only programs inside your Codespace can reach. The Collector adds the access token when it forwards the data. Its configuration, in `collector/config.yaml`, sends this header:

```text
Authorization: Api-Token dt0c01...
```

Dynatrace OTLP ingestion expects `Api-Token`, not `Bearer`. The MCP platform token you will use in Lab 3 is a different credential with a different scheme, and swapping them is a common cause of a 401.

**`enable_genai_semconv=True` makes the spans readable for Dynatrace.** OpenInference has its own attribute names, such as `llm.model_name`. Dynatrace AI Observability reads the OpenTelemetry `gen_ai.*` names instead, such as `gen_ai.request.model`. This option writes the `gen_ai.*` attributes next to the OpenInference ones. Without it, spans still arrive, but the token and cost queries in Lab 2 find nothing.

**The tracer provider also switches on the pipeline spans.** The RAG functions in `app/main.py` already have `@chain_step` and `@retriever_step` decorators, which do nothing until an OpenInference tracer provider exists. Your code provides one, so each pipeline step now becomes a span, and so does each HTTP request. This is why the code has to run before the rest of the file.

**The Collector prepares the data for Dynatrace.** OpenInference covers the application side. The Collector fills the remaining gaps before the data leaves the Codespace:

| What the Collector does | Why |
|---|---|
| Sets `gen_ai.response.model` from `gen_ai.request.model` | OpenInference's LangChain instrumentation does not record which model answered, and the cost queries in Lab 2 group by it |
| Removes OpenInference `llm.*` attributes that repeat a `gen_ai.*` attribute | Each prompt, answer and token count is stored once |
| Derives the metrics `gen_ai.client.token.usage` and `gen_ai.client.operation.duration` from the model-call spans | OpenInference sends spans only, and the AI Observability app charts token usage, cost and latency from these two metrics |
| Adds the Dynatrace endpoint and access token | The application never needs a credential |

The logs follow a different path: the application's log exporter, configured in the repository, still sends them to Dynatrace directly.

---

## Step 5: Start the Instrumented Application

### 5.1 Check the Python syntax

Before starting the application, run:

```bash
python -m py_compile app/main.py
```

No output means that the Python syntax is valid.

### 5.2 Start the application

In the first terminal, run:

```bash
python app/main.py
```

### 5.3 Check the startup output

The new lines to look for are:

```text
OpenInference initialised
   Service: ai-chat-service-{YOUR_ATTENDEE_ID}
   Sending spans to the Collector at http://localhost:4318
```

You should also still see the lines that were there in Lab 0, including the logging and FastAPI instrumentation messages, `RAG initialized successfully` and `Uvicorn running on http://0.0.0.0:8000`.

---

## Step 6: Generate Trace Data

### 6.1 Open the chat interface

The Codespace forwards port 8000 and opens the chat interface automatically. If the tab is no longer open, use the **Ports** tab and select the globe icon for port 8000.

### 6.2 Generate RAG traces

Make sure **Use Knowledge Base (RAG)** is enabled, and send these questions (they are also the suggestion buttons above the chat box):

```text
How does this chatbot work?
How do I find my traces in Dynatrace?
Explain Grail and DQL
How do I add OpenInference to this app?
```

Each answer should show a green **Grounded in N workshop sources** label.

### 6.3 Generate a direct LLM trace

Disable **Use Knowledge Base (RAG)** and send two of the same questions again:

```text
Explain Grail and DQL
How do I add OpenInference to this app?
```

These answers show an amber **General model knowledge** label. Compare them with the RAG answers in the next step.

### 6.4 Compare the two modes

| RAG enabled | RAG disabled |
|---|---|
| Classifies the question first | Sends the question directly |
| Vectorises the query locally | No retrieval step |
| Searches ChromaDB | No vector search |
| Adds retrieved context to the prompt | No retrieved context |
| Makes two model calls | Makes one model call |
| Returns knowledge-base sources | Returns no sources |

Generating both kinds of traffic now will make the differences easier to identify in Lab 2.

#### What to compare in the answers

Ask the same question with RAG on and off, then compare:

| Look for | RAG enabled | RAG disabled |
|---|---|---|
| Label above the answer | Grounded in N workshop sources | General model knowledge, not checked against workshop material |
| Product naming | Current names such as Dynatrace Intelligence and Grail | Often older or generic names |
| Your own app | Ends with an **In this workshop** section naming `ai-chat-service-{YOUR_ATTENDEE_ID}` | Cannot know your service name |
| Code | Uses the endpoint, headers and packages from this workshop | May import packages that do not exist |

The two questions you just asked in both modes, **Explain Grail and DQL** and **How do I add OpenInference to this app?**, show the clearest difference. Answers vary between runs, so ask a question twice if the first answer is unclear.

> **You will not see an embedding-model span.** Retrieval vectors are generated in-process by a local hashing function, so there is no call to a hosted embedding service and no embedding token cost. You will still see a `retrieve_documents` span, which records the question and the sections that ChromaDB returned.

---

## Step 7: Check for Export Errors

Neither terminal prints a message for every successful export, so the useful check is the absence of repeated errors.

- **The Collector terminal** shows problems between the Collector and Dynatrace. Look for `ERROR` lines, for example `Exporting failed` with `HTTP Status Code 401`, `403` or `404`.
- **The application terminal** shows problems between the application and the Collector. Look for lines that start with `WARNING opentelemetry` or `ERROR opentelemetry`, such as `Failed to export span batch`.

If neither terminal shows repeated errors, continue with Step 8.

---

## Step 8: Confirm Your Data in Dynatrace

1. Open the Dynatrace environment URL provided by your instructor and sign in.
2. Open **Search**, search for **AI Observability**, and open the app.
3. Select **Explorer** at the top of the app.

Within a minute or two, `ai-chat-service-{YOUR_ATTENDEE_ID}` should appear under **Service** on the left and in the table. That confirms that your traces travel all the way from the application, through the Collector, to Dynatrace. You explore them in Lab 2.

---

<div class="lab-checkpoint" markdown="1">

## Checkpoint

Work through these before moving on. If every item is true, you are ready for Lab 2.
{: .checkpoint-intro }

- Both `openinference` packages are enabled in `app/requirements.txt`, and the OpenTelemetry packages were left untouched
- `pip install -r app/requirements.txt` completed successfully
- The Collector is running in its own terminal and printed `Everything is ready`
- The instrumentation code is in `app/main.py` and `python -m py_compile app/main.py` reports no errors
- The application prints `OpenInference initialised` with your attendee ID in the service name
- You generated four RAG requests and two requests with RAG disabled
- No repeated export errors appear in either terminal
- `ai-chat-service-{YOUR_ATTENDEE_ID}` appears in the AI Observability Explorer

<div class="checkpoint-actions" markdown="1">
[Something isn't working](#troubleshooting){: .ws-btn-secondary }
[Continue to Lab 2](lab2-explore-traces){: .ws-btn-primary }
</div>

</div>

<div class="appendix" markdown="1">

## Troubleshooting

<details markdown="1">
<summary>ModuleNotFoundError: No module named 'openinference'</summary>

Confirm that both packages are enabled in `app/requirements.txt`:

```text
openinference-instrumentation==0.1.86
openinference-instrumentation-langchain==0.1.93
```

Then run `pip install -r app/requirements.txt` and verify with:

```bash
python -c "from openinference.instrumentation.langchain import LangChainInstrumentor; print('OpenInference is installed')"
```

</details>

<details markdown="1">
<summary>Dependency conflicts after installing</summary>

If pip reports conflicting OpenTelemetry versions, the pinned packages in `requirements.txt` were probably edited or duplicated. Restore the file so that only the two `openinference` lines were uncommented, then reinstall.

</details>

<details markdown="1">
<summary>pip install fails with network errors</summary>

Errors such as `Read timed out`, `SSLError` or `No matching distribution found for fastapi` mean that your Codespace cannot reliably reach the Python package index. Nothing is wrong with `requirements.txt`. The package named in the error is simply where the download failed.

Run the install once more:

```bash
python -m pip install -r app/requirements.txt
```

If it fails again, the Codespace's network connection is the problem, and retrying will not help. Create a new Codespace from the [Codespace creation page](https://codespaces.new/marc-mas-ferrer/ai-mcp-ilt). If the new one fails too, choose a different **Region** when you create the next one. In the new Codespace, repeat Lab 0 from Step 2 with the same Workshop ID, then redo the Lab 1 steps you had completed.

</details>

<details markdown="1">
<summary>The Collector reports that DT_ENDPOINT or DT_API_TOKEN is not set</summary>

`collector/run.sh` reads both values from `.env`. Open `.env` and confirm that both fields contain values:

```text
DT_ENDPOINT=https://YOUR_ENV.live.dynatrace.com/api/v2/otlp
DT_API_TOKEN=dt0c01....
```

`DT_ENDPOINT` must end with `/api/v2/otlp`. Then run `bash collector/run.sh` again.

</details>

<details markdown="1">
<summary>The Collector download fails</summary>

Errors from `curl`, or a message that the download does not match its checksum, mean that your Codespace could not download the Collector completely. Run `bash collector/run.sh` again. If it fails a second time, follow the advice in **pip install fails with network errors** above.

</details>

<details markdown="1">
<summary>The application cannot reach the Collector</summary>

Lines like these in the application terminal mean that the Collector is not running:

```text
WARNING opentelemetry.exporter.otlp.proto.http.trace_exporter: Transient error HTTPConnectionPool(host='localhost', port=4318): Max retries exceeded ... Connection refused
ERROR opentelemetry.exporter.otlp.proto.http.trace_exporter: Failed to export span batch due to timeout, max retries or shutdown.
```

The chat keeps working, but the traces of those requests are lost.

Open a second terminal and run `bash collector/run.sh`, as in Step 2. Traces from the requests you send after that reach Dynatrace.

</details>

<details markdown="1">
<summary>401 Unauthorized in the Collector terminal</summary>

The Collector terminal shows a line like this:

```text
12:03:29 ERROR Exporting failed. Dropping data.  otelcol.component.id=otlp_http/dynatrace  error=... responded with HTTP Status Code 401
```

Check:

- The value of `DT_API_TOKEN` in `.env`
- That no spaces or quotation marks surround the token
- That the `Authorization` header in `collector/config.yaml` still uses `Api-Token`, not `Bearer`

After fixing `.env`, stop the Collector with **Ctrl+C** and run `bash collector/run.sh` again. Do not print or share the complete token in the workshop chat.

</details>

<details markdown="1">
<summary>403 Forbidden in the Collector terminal</summary>

The token may be valid but missing an ingestion permission. The Collector sends traces and metrics, so the token needs the `openTelemetryTrace.ingest` and `metrics.ingest` scopes. Ask the instructor to verify the token scopes.

</details>

<details markdown="1">
<summary>404 Not Found in the Collector terminal</summary>

Confirm that `DT_ENDPOINT` in `.env` ends with `/api/v2/otlp` and has nothing after it. The Collector adds `/v1/traces` and `/v1/metrics` itself. Then restart the Collector.

</details>

<details markdown="1">
<summary>address already in use</summary>

Another copy of the program is already running.

- For port `4318`, a Collector is already running in another terminal. Use that one, or stop it with **Ctrl+C** before starting a new one.
- For port `8000`, the application is already running in another terminal. Stop it with **Ctrl+C**, then start it again.

</details>

<details markdown="1">
<summary>The application crashes after adding the code</summary>

Run `python -m py_compile app/main.py` and check that:

- The instrumentation code was inserted where the marker was, after `load_dotenv()`
- Every opening parenthesis has a closing parenthesis
- The indentation of the pasted code was not changed
- The original application code was not deleted

</details>

<details markdown="1">
<summary>The application works but no traces appear, or the service is missing from the Explorer</summary>

- Generate several new chat requests.
- Confirm that the application printed `OpenInference initialised`.
- Confirm that the Collector terminal is still open and printed `Everything is ready`.
- Check both terminals for export errors.
- Confirm that the service name contains the correct attendee ID.
- Expand the time range in Dynatrace and refresh.

</details>

<details markdown="1">
<summary>RAG works but no embedding-model span appears</summary>

This is expected. The workshop generates retrieval vectors locally, using a deterministic hashing function rather than a trained embedding model, so nothing is sent to a hosted embedding endpoint.

Look instead for the `retrieve_documents` span and the two chat-model calls.

</details>

<details markdown="1">
<summary>More spans appear than expected</summary>

FastAPI instrumentation, LangChain instrumentation and the pipeline decorators each create spans at different levels. In Lab 2, use the parent-child structure to distinguish HTTP spans, chain spans, the retriever span and LLM spans.

</details>

</div>

---

## Excellent Work

You have instrumented the application, routed its telemetry through an OpenTelemetry Collector, and generated both RAG and direct LLM traces.

In Lab 2, you will examine the trace hierarchy, inspect model calls, analyse token usage, and estimate model cost.

<div class="lab-nav">
  <a href="lab0-setup">← Lab 0: Setup</a>
  <a href="lab2-explore-traces">Lab 2: Explore Traces →</a>
</div>
