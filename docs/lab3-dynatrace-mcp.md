---
layout: default
title: Lab 3 - Dynatrace MCP
nav_order: 5
---

# Lab 3: Investigating AI Services with Dynatrace MCP

**Duration:** ~30 minutes

In this lab, you will use Dynatrace MCP from GitHub Copilot in VS Code to investigate the AI service instrumented in the previous labs.

Instead of switching between your code and the Dynatrace interface, you will ask questions about traces, token usage, latency, and simulated errors directly from your development environment.

---

## Learning Objectives

By the end of this lab, you will be able to:

- Explain how MCP connects an AI assistant with Dynatrace
- Verify the Dynatrace MCP connection in VS Code
- Query telemetry for your attendee-specific service
- Investigate LLM token usage and RAG latency
- Generate and analyse simulated application errors
- Ask Dynatrace MCP to create DQL for further investigation
- Improve MCP requests by adding precise scope and context

---

## What Is MCP?

**Model Context Protocol**, or MCP, is an open protocol that allows an AI assistant to work with external tools and data sources.

In this workshop, GitHub Copilot can use Dynatrace MCP tools to access permitted data from the workshop environment.

This allows you to:

- Query spans and logs
- Analyse token usage
- Review service latency
- Investigate application errors
- Generate DQL queries
- Continue an investigation without leaving VS Code

> MCP access is limited by the permissions assigned to the Dynatrace platform token configured by the instructor.

<div class="why-dynatrace" markdown="1">

## Why Connect an AI Assistant to Dynatrace?

| Without Dynatrace MCP | With Dynatrace MCP |
|---|---|
| Manually navigate between tools | Investigate from the IDE |
| Write every query from scratch | Request and refine DQL using natural language |
| Copy telemetry into the conversation | Allow the assistant to retrieve permitted data |
| Start every search independently | Continue with contextual follow-up questions |
| Manually prepare investigation summaries | Ask for a summary based on retrieved evidence |

MCP does not replace observability expertise. It helps you retrieve and analyse evidence more efficiently.

</div>

---

## How the Connection Is Configured

Your Codespace is already set up. The file `.mcp.json` defines a server named `Dynatrace-MCP`, connected over HTTP to the Dynatrace MCP gateway, and `configure.sh` inserted your platform token into its authorisation header during Lab 0.

> **That file now contains a live credential.** Do not commit it, share it, or paste its contents into Copilot Chat. The version tracked in the repository holds a placeholder, and only your local copy has the real token.

You do not need to verify the file by hand. The next step confirms the connection by using it, and if anything is wrong, the troubleshooting section at the end of this lab covers it.

---

## Step 1: Verify the Dynatrace MCP Connection

### 1.1 Open GitHub Copilot Chat

Copilot Chat is the **Chat** panel on the right of the Codespace. If it is closed, open it with the chat icon at the top of the window.

1. Under the chat box, set the mode to **Agent**, so that Copilot can use MCP tools.
2. Select **Configure Tools** (the tools icon in the chat box). The list includes **Dynatrace-MCP** and its tools. Make sure they are enabled.

### 1.2 Run a simple test

Enter:

```text
Use Dynatrace MCP to list the services with telemetry in the last hour.
```

Copilot asks permission before each Dynatrace MCP tool call, and one question usually needs two or three calls: one or two to write the DQL, then one to run it. Review each proposed action and select **Allow Once**, or open the arrow next to it to allow the tool for the rest of the session. The tool calls appear in the chat response, and that is your confirmation that MCP is connected.

A successful response should contain data retrieved from the workshop environment. The answer can take up to a minute.

> Each question in this lab runs several tool calls and counts toward your GitHub Copilot plan's requests.

### 1.3 Scope the investigation to your service

Run:

```text
Use Dynatrace MCP to find telemetry from the last hour for the service
ai-chat-service-{YOUR_ATTENDEE_ID}.

Tell me which data source and time range you queried.
```

The service name must exactly match the attendee ID configured in `.env`.

---

## Choose Your Investigation

The next exercises examine the same service from two perspectives.

<div class="persona-box developer" markdown="1">

### Investigate a RAG request from the IDE

Your goal is to understand:

- Which stages make up the RAG request
- Which operation takes the most time
- How token use differs between LLM calls
- What evidence is available when an error occurs

**Focus on:** Steps 2 and 3.

</div>

<div class="persona-box sre" markdown="1">

### Triage service behaviour

Your goal is to determine:

- How much traffic the service generated
- How many input and output tokens were used
- Which operations contribute the most latency
- Which simulated errors occurred
- How to summarise the evidence for another team

**Focus on:** Steps 4 and 5.

</div>

---

<div class="persona-section developer" markdown="1">

## Step 2: Investigate the RAG Pipeline

### 2.1 Find recent requests

Enter:

```text
Use Dynatrace MCP to find spans from the last hour for
ai-chat-service-{YOUR_ATTENDEE_ID}.

Summarise the number of spans by span name and sort the result from highest
to lowest count.
```

Review whether the result includes operations associated with:

- The `/chat` request
- The RAG pipeline
- Intent analysis
- Document retrieval (including the ChromaDB search)
- Context generation
- Response generation
- LLM calls

### 2.2 Analyse token usage

Enter:

```text
Use Dynatrace MCP to analyse spans from the last hour for
ai-chat-service-{YOUR_ATTENDEE_ID} where gen_ai.usage.input_tokens is present.

Return:
- total input tokens
- total output tokens
- request count
- average input tokens
- average output tokens
- a breakdown by gen_ai.response.model

Show the DQL used.
```

Compare the result with the token analysis performed in Lab 2.

### 2.3 Find the slowest operations

Enter:

```text
Use Dynatrace MCP to calculate the average and maximum duration by span name
for ai-chat-service-{YOUR_ATTENDEE_ID} during the last hour.

Sort the result by average duration in descending order and show the DQL used.
```

Use the result to identify whether most of the observed time is associated with:

- The complete HTTP request
- The parent RAG pipeline
- An LLM call
- Document retrieval
- Another operation

> Parent and child spans can overlap. Do not add the durations of every span and treat the result as total request time.

### 2.4 Compare RAG and direct requests

If you generated both request types in Lab 1, enter:

```text
Use Dynatrace MCP to compare recent traces for
ai-chat-service-{YOUR_ATTENDEE_ID}.

Identify one request that includes the rag_chat_pipeline span and one
request that does not. Compare their span structure and duration.

State clearly if the available telemetry is insufficient for the comparison.
```

This investigation should show that a RAG request contains more processing stages than a direct LLM request.

</div>

<div class="persona-section developer" markdown="1">

## Step 3: Investigate Simulated Errors

### 3.1 Generate errors

Return to the AI Chat interface.

1. Make sure **Use Knowledge Base (RAG)** is enabled.
2. Enable **Simulate Errors**.
3. Send four or five messages.
4. Disable the toggle when finished.

Every request fails while the toggle is enabled, so a handful of messages is enough. Each failed request appears in the chat as a red **Request failed** message. The application picks one of the following scenarios at random each time, and raises it inside the pipeline step it imitates, so that step's span is marked as failed in the trace:

| Error code | Simulated condition | Step that fails |
|---|---|---|
| `EMB_NULL_VECTOR` | Local vectorisation returned a null vector | `retrieve_documents` |
| `EMB_DIMENSION_MISMATCH` | Vector dimension mismatch, 384 expected and 0 received | `retrieve_documents` |
| `CHROMA_COLLECTION_ERR` | ChromaDB collection not found or corrupted | `retrieve_documents` |
| `DOC_NO_MATCHES` | Vector search returned no relevant documents | `retrieve_documents` |
| `RAG_CHAIN_TIMEOUT` | The RAG pipeline exceeded the simulated timeout | `rag_chat_pipeline` |
| `LLM_MALFORMED_RESPONSE` | The LLM gateway returned a malformed response | `generate_response` |
| `CTX_WINDOW_EXCEEDED` | The request exceeded the simulated context limit | `generate_response` |
| `CONTENT_FILTER_BLOCK` | The response was blocked by a simulated policy check | `generate_response` |

Because the scenario is chosen at random, you will not see every error code in your own data. Work with the ones that appear. With RAG disabled there is no pipeline, so only the last three codes can occur, with the stage `direct_model_call`. Their log records point at the request's `POST /chat` span, which fails with HTTP 500.

These are intentionally generated workshop errors. They do not indicate a failure in Amazon Bedrock, LiteLLM, ChromaDB, or Dynatrace.

### 3.2 Find the generated errors

Enter:

```text
Use Dynatrace MCP to find error logs from the last 30 minutes for
ai-chat-service-{YOUR_ATTENDEE_ID}.

Filter to records where error.simulated equals "true".
Summarise the count by error.code and sort from highest to lowest.
Show the DQL used.
```

The application writes the following structured log attributes:

- `error.code`
- `error.message`
- `error.stage`, the name of the step that failed
- `error.simulated`
- `attendee.id`

Each log record also carries the `trace_id` and `span_id` of the failing step, which links it to the trace.

### 3.3 Inspect the error details

Enter:

```text
Use Dynatrace MCP to retrieve the simulated error logs from the last 30 minutes
for ai-chat-service-{YOUR_ATTENDEE_ID}.

Return timestamp, error.code, error.message, error.stage, attendee.id,
trace_id, and span_id when these fields are available.

Sort the newest errors first.
```

### 3.4 Investigate one error type

Choose an error code that actually appears in your data, then adapt this request:

```text
Use Dynatrace MCP to investigate EMB_NULL_VECTOR errors from the last
30 minutes for ai-chat-service-{YOUR_ATTENDEE_ID}.

Show the matching log records, then use their trace_id to find the
trace and tell me which span failed. Explain what the application
simulated, but do not claim that real vectorisation failed.
```

This final instruction matters because the workshop deliberately generates the error.

### 3.5 Ask for a code-level recommendation

Enter:

```text
Review app/main.py and use the Dynatrace MCP evidence for the simulated
errors in ai-chat-service-{YOUR_ATTENDEE_ID}.

Suggest a small Python change that would handle an invalid retrieval result
gracefully. Separate:
1. what the telemetry shows
2. what the code currently does
3. your recommended change
```

Copilot can combine the local source code with evidence retrieved through Dynatrace MCP.

> Always review generated code before applying it. Telemetry can identify behaviour, but a suggested code change still requires engineering judgement.

</div>

---

<div class="persona-section sre" markdown="1">

## Step 4: Assess Service Usage

### 4.1 Summarise recent activity

Enter:

```text
Use Dynatrace MCP to summarise telemetry from the last hour for
ai-chat-service-{YOUR_ATTENDEE_ID}.

Include:
- span count
- earliest and latest start_time
- average span duration
- maximum span duration
- number of spans containing gen_ai.usage.input_tokens

Show the DQL used.
```

### 4.2 Analyse model usage

Enter:

```text
Use Dynatrace MCP to analyse LLM spans from the last hour for
ai-chat-service-{YOUR_ATTENDEE_ID}.

Group the result by gen_ai.response.model and return:
- request count
- total input tokens
- total output tokens
- average duration

Show the DQL used.
```

Each model is recorded by its LiteLLM alias, for example `amazon-nova-micro` or `amazon-nova-lite`, all served by Amazon Bedrock.

### 4.3 Identify unusual requests

Enter:

```text
Use Dynatrace MCP to find the 10 LLM spans with the highest input-token usage
for ai-chat-service-{YOUR_ATTENDEE_ID} during the last hour.

Return start_time, span name, model, input tokens, output tokens, and duration.
Explain any visible pattern without assuming a cause that is not present in
the telemetry.
```

This request separates observed data from interpretation.

</div>

<div class="persona-section sre" markdown="1">

## Step 5: Perform Error Triage

### 5.1 Generate the incident data

If you have not already generated errors, open the chat interface, enable **Simulate Errors**, send four or five messages, then disable the toggle again.

### 5.2 Create an error overview

Enter:

```text
Use Dynatrace MCP to summarise simulated errors from the last 30 minutes for
ai-chat-service-{YOUR_ATTENDEE_ID}.

Filter to error.simulated == "true" and return:
- total simulated errors
- count by error.code
- earliest error timestamp
- latest error timestamp
- affected error.stage values

Show the DQL used.
```

### 5.3 Build an error timeline

Enter:

```text
Use Dynatrace MCP to create a one-minute time series of simulated error logs
from the last 30 minutes for ai-chat-service-{YOUR_ATTENDEE_ID}.

Break down the result by error.code and show the DQL used.
```

### 5.4 Compare errors with requests

Enter:

```text
Use Dynatrace MCP to compare simulated error logs with /chat request spans
for ai-chat-service-{YOUR_ATTENDEE_ID} during the last 30 minutes.

Report the number of simulated-error logs and the number of /chat request
spans. Do not calculate an error-rate percentage unless the two datasets
represent comparable requests and can be correlated reliably.
```

This prevents an invalid error rate from being calculated using unrelated span and log counts.

### 5.5 Prepare an investigation summary

Enter:

```text
Based only on the Dynatrace MCP evidence from the last 30 minutes, prepare a
short technical summary for ai-chat-service-{YOUR_ATTENDEE_ID}.

Include:
- observed error codes
- error counts
- affected stages
- first and latest observed error
- any available trace correlation
- recommended next investigation step

State clearly that the errors were intentionally simulated for the workshop.
Do not claim a production root cause.
```

### 5.6 Generate a stakeholder update

Enter:

```text
Using the same Dynatrace MCP evidence, draft a concise stakeholder update.

Explain that:
- this was a controlled workshop exercise
- failures were intentionally generated
- the affected workshop service
- the observed error categories
- no production impact occurred

Do not invent customer impact, business impact, or a root cause.
```

</div>

---

## Bonus: Use Dynatrace Intelligence in a Notebook

You can perform a similar natural-language investigation directly in Dynatrace.

1. Open **Notebooks**.
2. Create or open your workshop Notebook.
3. Add a **Prompt** section.
4. Enter:

```text
Show the five LLM spans with the highest total token usage for
ai-chat-service-{YOUR_ATTENDEE_ID} during the last hour.

Include span name, response model, input tokens, output tokens, total tokens,
and duration. Sort by total tokens in descending order.
```

Review the generated query before relying on the result.

Useful resources:

- [Dynatrace Intelligence documentation](https://docs.dynatrace.com/docs/shortlink/dynatrace-intelligence-landing)
- [Dynatrace Intelligence announcement](https://www.dynatrace.com/news/blog/dynatrace-intelligence-at-the-core-of-autonomous-operations/)

---

## Step 6: MCP Investigation Practices

Three habits make MCP investigations more reliable.

**Scope every request.** A useful request names the service, the time range, the data source, and the fields or calculations you need. Compare:

```text
How is my service doing?
```

with:

```text
Use Dynatrace MCP to calculate the P95 duration of /chat request spans from
the last hour for ai-chat-service-{YOUR_ATTENDEE_ID}. Show the DQL used.
```

**Always ask for the DQL.** Every prompt in this lab ends with `Show the DQL used.` for a reason. It lets you verify the filters, confirm the selected fields, reuse the query in Dynatrace, and spot assumptions the assistant made on your behalf.

**Separate evidence from interpretation.** Adding a line such as `Separate observed evidence from interpretation. State when the available telemetry is insufficient.` reduces unsupported conclusions, which matters most when you are about to share a summary with someone else.

### Refine iteratively

Start broad, then narrow:

```text
Use Dynatrace MCP to summarise recent telemetry for
ai-chat-service-{YOUR_ATTENDEE_ID}.
```

```text
Which span names account for the highest average duration?
```

```text
Show the five slowest instances of the highest-latency span and include their
trace IDs.
```

```text
For those trace IDs, identify related errors or logs when available.
```

Each request builds on the previous answer, which is faster than writing one long query and easier to correct when a step goes wrong.

> Do not ask the assistant to modify the application automatically during the workshop. Review any recommendation first.

---

<div class="lab-checkpoint" markdown="1">

## Checkpoint

Tick each item as you confirm it. If every box is checked, you are ready for Lab 4.
{: .checkpoint-intro }

- Find `Dynatrace-MCP` in the Copilot tool list and run a request from Agent mode
- Retrieve telemetry for `ai-chat-service-{YOUR_ATTENDEE_ID}`, then review the generated DQL
- Analyse token usage and identify high-latency operations
- Generate simulated errors and query them using `error.code` and `error.simulated`
- Investigate one simulated error using logs and trace context
- Produce an evidence-based summary that distinguishes observation from conclusion

<div class="checkpoint-actions" markdown="1">
[Something isn't working](#troubleshooting){: .ws-btn-secondary }
[Continue to Lab 4](lab4-automation){: .ws-btn-primary }
</div>

</div>

<div class="appendix" markdown="1">

## Troubleshooting

<details markdown="1">
<summary>Dynatrace MCP does not appear in Copilot</summary>

1. Confirm `.mcp.json` exists.
2. Validate it:

```bash
python -m json.tool .mcp.json
```

3. Confirm that `.mcp.json` contains a platform token, without printing it. This command should print `1`:

```bash
grep -c 'Bearer dt0s16\.' .mcp.json
```

4. Rerun the personalised configuration command from Lab 0:

```bash
bash .devcontainer/configure.sh --attendee-id={YOUR_ATTENDEE_ID}
```

The command fails if you omit the attendee ID.

5. Run **Developer: Reload Window**.
6. Open a new Copilot Chat session in Agent mode.

</details>

<details markdown="1">
<summary>Authentication fails</summary>

Confirm that:

1. Lab 0's `configure.sh` completed successfully.
2. The VS Code window was reloaded after configuration.
3. The `Authorization` header in `.mcp.json` contains a token beginning with `dt0s16.` rather than an unreplaced placeholder.
4. The instructor-provided platform token has not expired or been replaced.

If the header still contains a placeholder, rerun the personalised configuration command and reload the window.

Do not paste the token into Copilot Chat or the terminal output.

</details>

<details markdown="1">
<summary>No data is returned</summary>

1. Confirm that `python app/main.py` is still running.
2. Confirm that the OpenTelemetry Collector is still running in its own terminal. If you closed it, run `bash collector/run.sh` again.
3. Generate several new chat requests.
4. Confirm that Lab 1 instrumentation initialised successfully.
5. Use the exact service name:

```text
ai-chat-service-{YOUR_ATTENDEE_ID}
```

6. Use a time range that includes the generated traffic.
7. Ask MCP to show the DQL so you can review the filters.

</details>

<details markdown="1">
<summary>Error queries return no data</summary>

Confirm that:

1. **Simulate Errors** was enabled when you sent the messages.
2. The query uses logs rather than only spans.
3. The query filters on the actual field names:
   - `error.simulated`
   - `error.code`
   - `error.message`
   - `error.stage`
4. The selected time range includes the generated errors.

</details>

<details markdown="1">
<summary>A specific error code returns nothing</summary>

Each simulated failure is chosen at random from eight scenarios, so your data will usually contain only some of them.

Run the summary query from Step 3.2 first to see which codes you actually generated, then investigate one of those.

</details>

<details markdown="1">
<summary>Copilot returns a generic answer without using Dynatrace</summary>

Rewrite the request explicitly:

```text
Use the Dynatrace MCP tools to answer this question. Do not answer from general
knowledge. Show the DQL and summarise the retrieved records.
```

Check the tool-call information in Copilot Chat to verify that a Dynatrace MCP tool was invoked. If Copilot never calls a tool, confirm that the chat is in **Agent** mode, open **Configure Tools**, and check that the `Dynatrace-MCP` tools are enabled.

</details>

<details markdown="1">
<summary>The generated DQL fails</summary>

Ask Copilot to correct the query:

```text
The generated DQL failed with this error:

[PASTE THE ERROR ONLY]

Correct the query without changing the intended service or time range.
```

Do not paste credentials or tokens into the chat.

</details>

<details markdown="1">
<summary>The assistant claims a production root cause</summary>

The errors in this lab are simulated. Use:

```text
Rewrite the conclusion using only the retrieved evidence. State explicitly
that the errors were intentionally simulated and do not represent a real
provider or infrastructure failure.
```

</details>

</div>

---

## What You Have Learned

<div class="persona-box developer" markdown="1">

You can now query Dynatrace telemetry from VS Code, follow a RAG request through its pipeline, retrieval and LLM spans, examine token usage and latency, and correlate simulated errors with trace context, all without leaving the IDE. You can also combine local source code with observability evidence and ask for DQL you can review and reuse.

**Your investigation workflow:** reproduce the behaviour, retrieve the evidence, inspect the relevant code, and only then propose a change.

</div>

<div class="persona-box sre" markdown="1">

You can scope MCP queries by service and time range, summarise token usage and model activity, identify high-latency operations, triage structured application errors, build an error timeline, and prepare both technical and stakeholder summaries without overstating what the data shows.

**Your triage workflow:** establish the scope, retrieve the data, identify the pattern, correlate the evidence, and communicate only what the telemetry supports.

</div>

---

## Next Step

In Lab 4, you will use DQL and Dynatrace Workflows to automate analysis and notification for the instrumented AI service.

<div class="lab-nav">
  <a href="lab2-explore-traces">← Lab 2: Explore Traces</a>
  <a href="lab4-automation">Lab 4: Automation →</a>
</div>
