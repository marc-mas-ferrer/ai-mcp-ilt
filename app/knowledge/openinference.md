---
title: OpenInference
topic: openinference
keywords: openinference, openllmetry, traceloop, arize
---

## What is OpenInference

OpenInference is an open-source project, created by Arize, that is built on OpenTelemetry for tracing LLM applications. It provides automatic instrumentation for popular AI frameworks and providers such as LangChain, OpenAI and Amazon Bedrock, capturing prompts, completions, token usage and latency as spans. This makes AI workloads observable in the same way as any other service, and because it emits standard OpenTelemetry spans, it works with Dynatrace without a proprietary agent. Dynatrace recommends OpenInference for OpenTelemetry-based AI Observability. This app uses the Python package openinference-instrumentation-langchain.

## What it captures

The LangChain instrumentor hooks into LangChain's callbacks, so there is little or no change to application code. For each LLM call you get a span with the model, the prompt and completion, input and output token counts, and latency. Errors are recorded on the span. With GenAI semantic conventions enabled, the attributes include gen_ai.usage.input_tokens, gen_ai.usage.output_tokens, gen_ai.request.model, gen_ai.provider.name, gen_ai.input.messages and gen_ai.output.messages. OpenInference also writes its own attributes, such as openinference.span.kind (CHAIN, RETRIEVER or LLM) and llm.token_count.prompt. It sends spans only, not metrics, so in this workshop the OpenTelemetry Collector derives the metrics. It has no ChromaDB instrumentation, so vector search is covered by the app's own retrieve_documents span.

## Setting up OpenInference

Instrumentation is switched on once at startup, after the environment is loaded. Example used in Lab 1, with its exact imports:

from openinference.instrumentation import TraceConfig, TracerProvider
from openinference.instrumentation.langchain import LangChainInstrumentor
from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace.export import BatchSpanProcessor

trace_config = TraceConfig(enable_genai_semconv=True)
tracer_provider = TracerProvider(
    resource=Resource.create({"service.name": f"ai-chat-service-{ATTENDEE_ID}"}),
    config=trace_config,
)
tracer_provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter(
    endpoint="http://localhost:4318/v1/traces",
)))
trace.set_tracer_provider(tracer_provider)
LangChainInstrumentor().instrument(tracer_provider=tracer_provider, config=trace_config)

The app sends its spans to the OpenTelemetry Collector at http://localhost:4318, not to Dynatrace, so it needs no access token. Start the Collector first, in its own terminal, with bash collector/run.sh. Install the packages by uncommenting the two openinference lines in requirements.txt.

## GenAI semantic conventions

OpenInference has its own attribute names, such as llm.model_name. Dynatrace AI Observability reads the OpenTelemetry gen_ai.* attributes instead, so this app sets enable_genai_semconv=True, which writes the gen_ai.* attributes next to the OpenInference ones. The environment variable OPENINFERENCE_ENABLE_GENAI_SEMCONV=true does the same. The LangChain instrumentation does not record a response model, so the workshop's OpenTelemetry Collector copies gen_ai.request.model into gen_ai.response.model.

## Chain and retriever decorators

Decorators group calls into a meaningful trace hierarchy. Once an OpenInference tracer provider is active, its tracers offer @tracer.chain for a pipeline step and @tracer.retriever for a retrieval step. In this app the chain rag_chat_pipeline contains the steps analyze_query_intent, retrieve_documents, generate_context and generate_response. Without decorators the LLM calls still appear, but not grouped under a pipeline.

Example:

tracer = trace.get_tracer(__name__)

@tracer.chain(name="rag_chat_pipeline")
def process_rag_chat(message): ...

@tracer.retriever(name="retrieve_documents")
def retrieve_documents(query): ...

## Hiding prompts and completions

By default OpenInference records prompts and completions on spans, which is what makes debugging possible. Because these can contain sensitive data, capture can be turned off with TraceConfig options such as hide_inputs and hide_outputs, or with the environment variables OPENINFERENCE_HIDE_INPUTS and OPENINFERENCE_HIDE_OUTPUTS set to true. Token counts and latency are still recorded.

## OpenLLMetry and OpenInference

OpenLLMetry is an older open-source instrumentation project from Traceloop, installed with the traceloop-sdk package. Earlier versions of this workshop used it. Dynatrace ends support for OpenLLMetry on January 31, 2027: traces sent with it are still ingested and processed, but Dynatrace no longer fixes related bugs. Existing applications should migrate to OpenInference. Do not run both for the same library in one process, because every call would be recorded twice.

## Common mistakes

Leaving out enable_genai_semconv, so spans arrive but AI Observability shows no model or token data. Starting the app without the Collector, or closing its terminal, so spans are lost. DT_ENDPOINT missing the /api/v2/otlp suffix. Using Bearer instead of Api-Token in the Collector's header. Placing the setup code before load_dotenv, so the environment values are empty. Forgetting to restart the app after editing, because auto-reload is disabled to avoid duplicate OpenTelemetry initialisation.
