---
layout: default
title: Lab 1 - AI Instrumentation
nav_order: 3
---

# Lab 1: Instrumenting an AI Application with OpenInference

**Duration:** ~15 minutes

In this lab, you will add OpenInference instrumentation to the sample RAG application and send its AI traces to Dynatrace.

The application already sends logs to Dynatrace. This is configured in the repository. What is missing is the AI telemetry: prompts, completions, token usage, and the structure of the RAG pipeline. That is what you add here.

## Learning Objectives

By the end of this lab, you will be able to:

- Explain how OpenInference extends OpenTelemetry for AI applications
- Add OpenInference instrumentation to a Python application
- Configure OTLP trace export to Dynatrace
- Generate traces from RAG and direct LLM requests
- Verify that the application is exporting telemetry successfully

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

Save the file.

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

## Step 2: Add Dynatrace Instrumentation

### 2.1 Open the application

Open `app/main.py`.

### 2.2 Find the instrumentation marker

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

### 2.3 Replace the marker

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

# Read the Dynatrace configuration loaded from .env
ATTENDEE_ID = os.getenv("ATTENDEE_ID", "workshop-attendee")
DT_ENDPOINT = os.getenv("DT_ENDPOINT")
DT_API_TOKEN = os.getenv("DT_API_TOKEN")

# Initialise OpenInference only when the required Dynatrace values are present
if DT_ENDPOINT and DT_API_TOKEN:
    # Record the gen_ai.* attributes that Dynatrace AI Observability reads
    trace_config = TraceConfig(enable_genai_semconv=True)

    # The service name identifies your application in Dynatrace
    tracer_provider = TracerProvider(
        resource=Resource.create({"service.name": f"ai-chat-service-{ATTENDEE_ID}"}),
        config=trace_config,
    )

    # Send the spans to Dynatrace over OTLP
    span_exporter = OTLPSpanExporter(
        endpoint=f"{DT_ENDPOINT}/v1/traces",
        headers={"Authorization": f"Api-Token {DT_API_TOKEN}"},
    )
    tracer_provider.add_span_processor(BatchSpanProcessor(span_exporter))
    trace.set_tracer_provider(tracer_provider)

    # Create a span for every LangChain model call
    LangChainInstrumentor().instrument(
        tracer_provider=tracer_provider,
        config=trace_config,
    )

    print("OpenInference initialised")
    print(f"   Service: ai-chat-service-{ATTENDEE_ID}")
    print(f"   Endpoint: {DT_ENDPOINT}/v1/traces")
else:
    print("Dynatrace configuration not found")
    print("   Check DT_ENDPOINT and DT_API_TOKEN in .env")
```

Save `app/main.py`.

> **Position matters.** Add this code where the marker was, which is after `load_dotenv()` has run. Do not move it to the very top of the file, or the environment configuration will not be loaded yet.

---

## Step 3: Understand What You Added

Four things in that code are worth understanding before you continue.

**The service name makes your telemetry findable.** `ATTENDEE_ID` comes from the `.env` file you configured in Lab 0, and it is used to build the service name:

```text
ai-chat-service-{YOUR_ATTENDEE_ID}
```

Every attendee sends data to the same Dynatrace environment, so this is how you filter for your own traces in Lab 2.

**The authentication header uses `Api-Token`, not `Bearer`.** Dynatrace OTLP ingestion expects:

```text
Authorization: Api-Token dt0c01...
```

Do not change this to `Bearer`. The MCP platform token you will use in Lab 3 is a different credential with a different scheme, and swapping them is a common cause of a 401.

**`enable_genai_semconv=True` makes the spans readable for Dynatrace.** OpenInference has its own attribute names, such as `llm.model_name`. Dynatrace AI Observability reads the OpenTelemetry `gen_ai.*` names instead, such as `gen_ai.request.model`. This option writes the `gen_ai.*` attributes next to the OpenInference ones. Without it, spans still arrive, but the token and cost queries in Lab 2 find nothing.

**The tracer provider also switches on the pipeline spans.** The RAG functions in `app/main.py` already have `@chain_step` and `@retriever_step` decorators, which do nothing until an OpenInference tracer provider exists. Your code provides one, so each pipeline step now becomes a span, and so does each HTTP request. This is why the code has to run before the rest of the file.

---

## Step 4: Start the Instrumented Application

### 4.1 Check the Python syntax

Before starting the application, run:

```bash
python -m py_compile app/main.py
```

No output means that the Python syntax is valid.

### 4.2 Start the application

```bash
python app/main.py
```

### 4.3 Check the startup output

The new line to look for is:

```text
OpenInference initialised
   Service: ai-chat-service-{YOUR_ATTENDEE_ID}
   Endpoint: https://YOUR_ENV.live.dynatrace.com/api/v2/otlp/v1/traces
```

You should also still see the lines that were there in Lab 0, including the logging and FastAPI instrumentation messages, `RAG initialized successfully` and `Uvicorn running on http://0.0.0.0:8000`.

Do not continue if the application reports:

```text
Dynatrace configuration not found
```

That message means `DT_ENDPOINT` or `DT_API_TOKEN` is missing from `.env`.

---

## Step 5: Generate Trace Data

### 5.1 Open the chat interface

The Codespace forwards port 8000 and opens the chat interface automatically. If the tab is no longer open, use the **Ports** tab and select the globe icon for port 8000.

### 5.2 Generate RAG traces

Make sure **Use Knowledge Base (RAG)** is enabled, and send these questions (they are also the suggestion buttons above the chat box):

```text
How does this chatbot work?
How do I find my traces in Dynatrace?
Explain Grail and DQL
How do I add OpenInference to this app?
```

Each answer should show a green **Grounded in N workshop sources** label.

### 5.3 Generate a direct LLM trace

Disable **Use Knowledge Base (RAG)** and send two of the same questions again:

```text
Explain Grail and DQL
How do I add OpenInference to this app?
```

These answers show an amber **General model knowledge** label. Compare them with the RAG answers in the next step.

### 5.4 Compare the two modes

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

> **Tip:** Automatic span names and attributes can vary between instrumentation versions. In Lab 2, identify spans by their position and purpose rather than by one exact name.

---

## Step 6: Check for Export Errors

Review the terminal after generating the requests.

The application does not print a success message for every exported batch, so the useful check is the absence of repeated errors. Look for messages containing `401`, `403`, `404`, `OTLP` or `export`.

If no export errors appear, continue to the checkpoint.

---

<div class="lab-checkpoint" markdown="1">

## Checkpoint

Work through these before moving on. If every item is true, you are ready for Lab 2.
{: .checkpoint-intro }

- Both `openinference` packages are enabled in `app/requirements.txt`, and the OpenTelemetry packages were left untouched
- `pip install -r app/requirements.txt` completed successfully
- The instrumentation code is in `app/main.py` and `python -m py_compile app/main.py` reports no errors
- The application prints `OpenInference initialised` with your attendee ID in the service name
- You generated at least three RAG requests and one request with RAG disabled
- No repeated OTLP export errors appear in the terminal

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
<summary>Dynatrace configuration not found</summary>

Open `.env` and confirm that both fields contain values:

```text
DT_ENDPOINT=https://YOUR_ENV.live.dynatrace.com/api/v2/otlp
DT_API_TOKEN=dt0c01....
```

Then stop and restart the application.

</details>

<details markdown="1">
<summary>401 Unauthorized</summary>

Check:

- The value of `DT_API_TOKEN`
- That no spaces or quotation marks surround the token
- That the header uses `Api-Token`, not `Bearer`

Do not print or share the complete token in the workshop chat.

</details>

<details markdown="1">
<summary>403 Forbidden</summary>

The token may be valid but missing the required ingestion permission. Ask the instructor to verify the token scopes.

</details>

<details markdown="1">
<summary>404 Not Found</summary>

Two parts of the address have to be right:

- `DT_ENDPOINT` in `.env` ends with `/api/v2/otlp` and nothing after it
- The exporter in `app/main.py` adds the trace path: `endpoint=f"{DT_ENDPOINT}/v1/traces"`

The startup output shows the result. It should end with `/api/v2/otlp/v1/traces`.

</details>

<details markdown="1">
<summary>The application crashes after adding the code</summary>

Run `python -m py_compile app/main.py` and check that:

- The instrumentation code was inserted where the marker was, after `load_dotenv()`
- Every opening parenthesis has a closing parenthesis
- The `if` and `else` blocks use consistent indentation
- The original application code was not deleted

</details>

<details markdown="1">
<summary>The application works but no traces appear</summary>

- Generate several new chat requests.
- Confirm that the application printed `OpenInference initialised`.
- Check the terminal for exporter errors.
- Confirm that the service name contains the correct attendee ID.
- Expand the time range in Dynatrace and refresh.

</details>

<details markdown="1">
<summary>RAG works but no embedding-model span appears</summary>

This is expected. The workshop generates retrieval vectors locally, using a deterministic hashing function rather than a trained embedding model, so nothing is sent to a hosted embedding endpoint.

Look instead for the `retrieve_documents` span and the two chat-model calls.

</details>

<details markdown="1">
<summary>More traces appear than expected</summary>

FastAPI instrumentation, LangChain instrumentation and the pipeline decorators each create spans at different levels. In Lab 2, use the parent-child structure to distinguish HTTP spans, chain spans, the retriever span and LLM spans.

</details>

</div>

---

## Excellent Work

You have instrumented the application and generated both RAG and direct LLM traces.

In Lab 2, you will examine the trace hierarchy, inspect model calls, analyse token usage, and estimate model cost.

<div class="lab-nav">
  <a href="lab0-setup">← Lab 0: Setup</a>
  <a href="lab2-explore-traces">Lab 2: Explore Traces →</a>
</div>
