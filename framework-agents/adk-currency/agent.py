"""Currency Agent on Google ADK, served over A2A 1.0 with `to_a2a`.

An `LlmAgent` with a real `convert` tool. No model key is available for this test, so the model is scripted: it reads
"<amount> <CUR> to <CUR>" from the request, calls the tool, and words the tool's result. Everything else (the agent,
the tool call, the A2A server, the task lifecycle) is ADK's own.

Run: uv run --project ../../../a2a-v1-poc/a2a-toolkit-e2e/cross-framework-bal/adk python agent.py  (port 19601)
"""
import os
import re
from typing import AsyncGenerator

import uvicorn
from google.adk.a2a.utils.agent_to_a2a import to_a2a
from google.adk.agents import LlmAgent
from google.adk.models.base_llm import BaseLlm
from google.adk.models.llm_request import LlmRequest
from google.adk.models.llm_response import LlmResponse
from google.genai import types

PORT = int(os.environ.get("PORT", "19601"))

# Units of each currency per 1 USD (fixed for the test).
RATES = {"USD": 1.0, "LKR": 300.0, "EUR": 0.92, "GBP": 0.79, "INR": 83.0, "JPY": 150.0}


def convert(amount: float, source: str, target: str) -> dict:
    """Converts an amount between two currencies.

    Args:
        amount: How much of the source currency.
        source: Three-letter code of the currency to convert from, such as USD.
        target: Three-letter code of the currency to convert to, such as LKR.
    """
    source, target = source.upper(), target.upper()
    if source not in RATES or target not in RATES:
        return {"error": f"no rate for {source} or {target}; known: {', '.join(RATES)}"}
    value = amount / RATES[source] * RATES[target]
    return {"result": f"{amount:g} {source} is {value:,.2f} {target}"}


class ScriptedLlm(BaseLlm):
    """Stands in for a model: calls `convert` for a conversion request, then words the result."""

    model: str = "scripted"

    async def generate_content_async(self, llm_request: LlmRequest, stream: bool = False
                                     ) -> AsyncGenerator[LlmResponse, None]:
        last = llm_request.contents[-1]
        for part in last.parts or []:
            if part.function_response:
                r = part.function_response.response or {}
                text = r.get("result") or r.get("error") or str(r)
                yield LlmResponse(content=types.Content(role="model", parts=[types.Part(
                    text=f"{text} (Currency Agent on Google ADK, fixed test rates)")]))
                return
        request = " ".join(p.text or "" for p in last.parts or [])
        m = re.search(r"([\d][\d,]*\.?\d*)\s*([A-Za-z]{3})\b.*?\b(?:to|in|into)\s+([A-Za-z]{3})\b", request)
        if not m:
            yield LlmResponse(content=types.Content(role="model", parts=[types.Part(
                text="Give me an amount and two currencies, for example: convert 100 USD to LKR.")]))
            return
        args = {"amount": float(m[1].replace(",", "")), "source": m[2].upper(), "target": m[3].upper()}
        yield LlmResponse(content=types.Content(role="model", parts=[types.Part(
            function_call=types.FunctionCall(name="convert", args=args))]))


agent = LlmAgent(
    name="currency_agent",
    description="Converts amounts between currencies (USD, LKR, EUR, GBP, INR, JPY) at fixed test rates.",
    instruction="Convert currencies with the convert tool.",
    model=ScriptedLlm(),
    tools=[convert],
)

app = to_a2a(agent, host="127.0.0.1", port=PORT)

if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=PORT)
