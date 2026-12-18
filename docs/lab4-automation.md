---
layout: default
title: Lab 4 - Workflow Automation
nav_order: 6
---

# Lab 4: Automating AI Usage Monitoring

**Duration:** ~30 minutes

In this lab, you will create a Dynatrace Workflow that analyses token usage for your AI service and sends you an email when usage exceeds a defined threshold.

This turns the DQL analysis created in Lab 2 into a repeatable automated process.

---

## Learning Objectives

By the end of this lab, you will be able to:

- Create and run a Dynatrace Workflow
- Execute a DQL query from a workflow
- Enrich token data with model pricing from a Grail lookup table
- Add a condition based on token usage
- Include query results in a notification
- Test and review a workflow execution

---

<div class="why-dynatrace" markdown="1">

## From Analysis to Automation

In Lab 2, you manually queried token usage and estimated model cost.

A workflow allows the same analysis to run automatically.

| Manual analysis | Automated workflow |
|---|---|
| Open a Notebook | Run on a schedule |
| Execute DQL manually | Execute DQL automatically |
| Review the result | Evaluate a condition |
| Decide whether action is needed | Run a notification task |
| Repeat the process later | Reuse the same workflow |

The workflow does not automatically determine whether token usage is good or bad. You define the query, threshold, and resulting action.

</div>

---

## Step 1: Prepare the Workshop Data

Before creating the workflow, make sure your service has recent trace data.

### 1.1 Generate additional traffic

Open the AI Chat interface and send several messages with **Use Knowledge Base (RAG)** enabled.

Example questions:

```text
How does this chatbot work?
```

```text
How do I find my traces in Dynatrace?
```

```text
How do I add OpenInference to this app?
```

```text
Explain how Grail supports observability analysis.
```

Each RAG request generates two LLM calls (intent classification and the answer), giving the workflow enough token data to analyse. Keep **Use Knowledge Base (RAG)** switched on while you do this.

### 1.2 Verify the pricing lookup table

Open a Dynatrace Notebook and run:

```dql
load "/lookups/ai/llm/model-costs"
```

The result should include a pricing record for each model alias your spans record, such as `amazon-nova-micro` and `amazon-nova-lite`.

The lookup fields should be:

- `model`
- `input_cost_per_million_usd`
- `output_cost_per_million_usd`

Do not continue if the lookup table cannot be loaded.

---

## Step 2: Create the Workflow

### 2.1 Open Workflows

1. Open **Workflows** in Dynatrace.
2. Select **+ Blank workflow**.
3. Select the title **Untitled workflow** at the top and rename the workflow:

```text
AI Usage Monitor - {YOUR_ATTENDEE_ID}
```

### 2.2 Select a trigger

In the **Select a trigger** panel, choose **Time interval trigger** and set **Run every (mins)** to:

```text
15
```

The trigger shows **Drafts are not triggered**. Your workflow stays a draft for the whole lab, and a draft never runs on its schedule: you run it by hand instead. Do not select **Deploy**. A deployed workflow runs every 15 minutes and sends an email each time its condition is true.

> In a real environment, the schedule should reflect the required monitoring frequency and the expected volume of telemetry.

---

## Step 3: Add the Token-Usage Query

### 3.1 Add a DQL task

1. Select the **+** below the trigger.
2. Choose **Execute DQL Query**.
3. Select the task name at the top of the side panel and rename it:

```text
get_token_usage
```

4. Paste the following DQL into **DQL query**:

```dql
// Token usage and estimated cost for this attendee, all models together
fetch spans, from: now()-2h
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| lookup [load "/lookups/ai/llm/model-costs"],
    sourceField:gen_ai.response.model,
    lookupField:model,
    prefix:"pricing."
| fieldsAdd call_cost_usd = (
      gen_ai.usage.input_tokens * pricing.input_cost_per_million_usd
    + gen_ai.usage.output_tokens * pricing.output_cost_per_million_usd
  ) / 1000000.0
| summarize {
    request_count = count(),
    total_input_tokens = sum(gen_ai.usage.input_tokens),
    total_output_tokens = sum(gen_ai.usage.output_tokens),
    estimated_cost_usd = sum(call_cost_usd),
    unpriced_calls = countIf(isNull(pricing.model))
  }
| fieldsAdd
    total_input_tokens = coalesce(total_input_tokens, 0.0),
    total_output_tokens = coalesce(total_output_tokens, 0.0),
    estimated_cost_usd = round(coalesce(estimated_cost_usd, 0.0), decimals: 6)
| fieldsAdd total_tokens = total_input_tokens + total_output_tokens
```

This is the cost calculation from Lab 2, Step 8.2, with two changes for automation:

- **One row for the whole service.** The price is looked up for each model call, then everything is added up. The condition and the email in the next steps can then cover all models at once, and the query returns one row even when there was no traffic.
- **An explicit time range.** `from: now()-2h` makes the query read the last two hours, whatever the task's defaults.

`unpriced_calls` counts the model calls whose model has no price in the lookup table, so a missing price does not go unnoticed.

> **Overlapping runs.** The workflow runs every 15 minutes but reads two hours, so consecutive runs count the same tokens again. That is acceptable for the workshop, where the goal is to see the mechanism work. A production version would match the time range to the schedule, for example `from: now()-15m`.

### 3.2 Save and test the task

1. Select **Create draft** at the top of the workflow. You must save the draft before you can run a task. Later saves use **Save draft**.
2. Select **Run task** at the top of the task panel, then **Run task** again in the window that opens.
3. The first time you run a workflow, Dynatrace asks you to **Allow Dynatrace to run workflows**. Select **Allow & Run**. This lets the workflows you own run with your permissions.

The task should finish with **Success**. Open its **Result** tab: `records` contains one record with `request_count`, the input, output and total tokens, `estimated_cost_usd` and `unpriced_calls`.

The estimated cost will be very small. This is expected because the workshop models are inexpensive and the workshop generates limited traffic.

Close the window to return to the workflow.

---

## Step 4: Add an Email Notification

### 4.1 Add the email task

1. Point to the `get_token_usage` task and select the **+** below it.
2. Choose **Send email**.
3. Rename the task:

```text
send_usage_alert
```

4. In **To**, enter your own email address, the one you use to sign in to Dynatrace.
5. In **Subject**, enter:

```text
AI usage notification - {YOUR_ATTENDEE_ID}
```

### 4.2 Write the message

In **Message**, enter:

{% raw %}

```text
AI usage notification

Service: ai-chat-service-{YOUR_ATTENDEE_ID}
Model calls in the last two hours: {{ result("get_token_usage").records[0].request_count }}
Input tokens: {{ result("get_token_usage").records[0].total_input_tokens }}
Output tokens: {{ result("get_token_usage").records[0].total_output_tokens }}
Total tokens: {{ result("get_token_usage").records[0].total_tokens }}
Estimated model cost: ${{ result("get_token_usage").records[0].estimated_cost_usd }}

This notification was generated by the Dynatrace AI observability workshop.
```

{% endraw %}

The editor turns each `{{ ... }}` expression into a chip. That is expected: when the task runs, each chip is replaced with the value from `get_token_usage`.

### 4.3 Set the run condition

The email should be sent only when token usage is high. Open the task's **Conditions** tab. **Run this task if** already says that `get_token_usage` must succeed. In **And custom condition was met**, enter:

{% raw %}

```text
{{ result("get_token_usage").records[0].total_tokens > 1000 }}
```

{% endraw %}

The task now runs only when the service used more than 1,000 tokens in the last two hours; otherwise it is discarded.

> The threshold is deliberately low so that the condition can be tested during the workshop. It is not a recommended production threshold.

---

## Step 5: Save and Test the Workflow

### 5.1 Review the workflow

Your completed workflow should look like:

```text
Time interval trigger (every 15 minutes)
  └── Execute DQL Query: get_token_usage
      └── Send email: send_usage_alert
          (condition: total_tokens > 1000)
```

### 5.2 Save the draft

Select **Save draft**.

### 5.3 Run the workflow

Select **Run**. A manual run starts the workflow immediately, whatever its trigger, and opens the execution.

### 5.4 Review the execution

Select each task in the execution to see its details. Confirm that:

1. `get_token_usage` shows **Success**
2. Its result contains one record
3. `send_usage_alert` shows **Success**, its **Conditions** show **matched**, and its log says `Email request accepted for at least one recipient`
4. The email arrives in your inbox

### 5.5 Test the false path

Select **Edit workflow**, open `send_usage_alert`, and on its **Conditions** tab raise the threshold to a value larger than your recorded token usage:

{% raw %}

```text
{{ result("get_token_usage").records[0].total_tokens > 1000000 }}
```

{% endraw %}

Save the draft and run the workflow again.

This time `send_usage_alert` shows **Discarded**, with the state information `Task conditions not met, discarded`, and no email is sent.

Restore the workshop threshold afterwards, and save the draft:

{% raw %}

```text
{{ result("get_token_usage").records[0].total_tokens > 1000 }}
```

{% endraw %}

This confirms that the workflow does not send a notification on every execution.

### 5.6 Leave the workflow as a draft

Leave the workflow as a draft when you finish, so it never runs on its schedule. If you selected **Deploy** by mistake, open the workflow, turn off the switch on the **Schedule** trigger, and save, or delete the workflow.

---

## Step 6: Find the Operations Using the Most Tokens

If time permits, run this query in your workshop Notebook to see which operations consume the most tokens.

This is an analysis query rather than part of the workflow, so it does not need a task or a connection.

```dql
// Token usage by operation
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| summarize {
    total_input_tokens = sum(gen_ai.usage.input_tokens),
    total_output_tokens = sum(gen_ai.usage.output_tokens),
    avg_input_tokens = avg(gen_ai.usage.input_tokens),
    avg_output_tokens = avg(gen_ai.usage.output_tokens),
    maximum_input_tokens = max(gen_ai.usage.input_tokens),
    request_count = count()
  }, by: {span.name, gen_ai.response.model}
| fieldsAdd total_tokens =
    total_input_tokens + total_output_tokens
| sort total_tokens desc
| limit 10
```

Use the result to identify:

- Which LLM operation consumed the most tokens
- Whether input tokens or output tokens dominate
- Whether one operation has an unusually high average
- Whether a small number of requests generated most of the usage

If you want this inside the workflow, add it as a second **Execute DQL Query** task named `get_usage_by_operation`, connected directly to the trigger so that it runs independently of the condition. You can then reference its result in the email.

> Do not add token totals from parent pipeline spans and child LLM spans unless both contain token attributes. The query deliberately includes only spans with `gen_ai.usage.input_tokens`.

---

## Bonus: Estimate Projected Usage Carefully

Projecting a short workshop sample over an entire month can produce a misleading result.

If you extend this workflow for a real service:

1. Use a consistent reporting period.
2. Confirm that traffic during that period is representative.
3. Separate weekdays, weekends, and unusual traffic.
4. Include the model identifier in the calculation.
5. Keep prices in a lookup table rather than hardcoding them.
6. Label projected values as estimates.

A simple multiplication of one workshop execution by 30 is not a reliable monthly forecast.

---

<div class="lab-checkpoint" markdown="1">

## Checkpoint

Work through these before finishing. If every item is true, the lab is complete.
{: .checkpoint-intro }

- You created `AI Usage Monitor - {YOUR_ATTENDEE_ID}` with a time interval trigger
- `get_token_usage` runs successfully and returns one record with token totals and an estimated cost
- `send_usage_alert` has a condition that reads the result of `get_token_usage`
- You ran the workflow with the condition true (the email arrived) and false (the email task was discarded)
- The workflow is still a draft, so it never runs on its schedule

<div class="checkpoint-actions" markdown="1">
[Something isn't working](#troubleshooting){: .ws-btn-secondary }
[View the Resources page](resources){: .ws-btn-primary }
</div>

</div>

<div class="appendix" markdown="1">

## Troubleshooting

<details markdown="1">
<summary>Run task is not available</summary>

Save the workflow first with **Create draft** (or **Save draft**). A task can only run once the workflow has been saved as a draft.

</details>

<details markdown="1">
<summary>The task fails with a permission error</summary>

The first run asks you to **Allow Dynatrace to run workflows**. If you selected **Cancel**, run the task again and select **Allow & Run**. If the error continues, ask the instructor to check that your workshop account may run workflows.

</details>

<details markdown="1">
<summary>The query returns zero tokens</summary>

The query always returns one record, so zero tokens means that no model calls from your service fell in the last two hours. Check:

1. The attendee ID in the query
2. Whether the application and the Collector are still running
3. Whether you sent chat requests with **Use Knowledge Base (RAG)** enabled in the last two hours

Run this query in a Notebook to see your recent model calls:

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.usage.input_tokens)
| fields
    start_time,
    span.name,
    gen_ai.response.model,
    gen_ai.usage.input_tokens,
    gen_ai.usage.output_tokens
| sort start_time desc
| limit 20
```

</details>

<details markdown="1">
<summary>unpriced_calls is above zero, or the estimated cost looks too low</summary>

Some model calls recorded a model that the pricing lookup does not contain, so they add tokens but no cost.

Check the recorded model values:

```dql
fetch spans
| filter service.name == "ai-chat-service-{YOUR_ATTENDEE_ID}"
| filter isNotNull(gen_ai.response.model)
| summarize request_count = count(), by: {gen_ai.response.model}
```

Then inspect the lookup:

```dql
load "/lookups/ai/llm/model-costs"
```

Every value in `gen_ai.response.model` must exist in the lookup table's `model` field. If a different value is recorded, the instructor must add that exact value to the lookup table.

</details>

<details markdown="1">
<summary>The lookup table cannot be loaded</summary>

Confirm that:

1. The path is exactly `/lookups/ai/llm/model-costs`
2. Your workshop account can read Grail lookup files
3. The lookup was uploaded successfully
4. The table is available in the same Dynatrace environment

</details>

<details markdown="1">
<summary>The condition always evaluates to false</summary>

Open the result of `get_token_usage` and note the value of `total_tokens`.

Set the workshop threshold below that value and run the workflow again.

Do not leave an artificially low threshold in a production workflow.

</details>

<details markdown="1">
<summary>The email does not arrive</summary>

Check:

1. That `send_usage_alert` shows **Success** and its log says `Email request accepted for at least one recipient`
2. The address in **To**
3. Your spam or junk folder

If `send_usage_alert` shows **Discarded**, its condition was false: see the previous entry.

</details>

<details markdown="1">
<summary>The email shows the expressions instead of values</summary>

Each expression must be written exactly as shown, including the double braces. In the editor, a correct expression turns into a chip. Retype any expression that stays plain text.

</details>

</div>

---

## What You Have Learned

<div class="persona-box developer" markdown="1">

You can now automate a DQL query for your AI service, monitor input and output token usage, trigger an action only when a threshold is exceeded, identify which operations consume the most tokens, and use workflow execution details to troubleshoot the automation itself.

**Practical use:** schedule lightweight checks that highlight unusual growth in prompt size, model output, or request volume.

</div>

<div class="persona-box sre" markdown="1">

You can enrich telemetry with centrally maintained pricing data, calculate estimated cost without hardcoding prices, configure conditional execution, connect observability analysis to a notification action, and test both the positive and negative paths before relying on a workflow.

**Practical use:** turn repeatable AI usage analysis into monitored operational processes.

</div>

---

## Take It Further

Ideas for extending the workshop workflow:

| Workflow | Detection | Possible action |
|---|---|---|
| Token usage monitor | Token volume exceeds a reviewed threshold | Notify the service owner |
| Large-prompt monitor | Average input tokens increase | Review prompts and retrieved context |
| Output growth monitor | Average output tokens increase | Review response-length instructions |
| LLM latency monitor | Model-call latency exceeds expectations | Investigate the gateway and provider call |
| Simulated-error summary | Workshop error logs are detected | Send a training summary |
| Weekly usage report | Scheduled reporting period completes | Send usage and cost estimates |
| Lookup validation | An observed model has no pricing match | Notify the lookup-table owner |

These examples require review and adaptation before production use.

---

## Lab Complete

You have created a workflow that retrieves AI telemetry, enriches it with pricing data, evaluates a token threshold, and conditionally runs a notification.

<div class="lab-nav">
  <a href="lab3-dynatrace-mcp">← Lab 3: Dynatrace MCP</a>
  <a href="resources">View Resources →</a>
</div>
