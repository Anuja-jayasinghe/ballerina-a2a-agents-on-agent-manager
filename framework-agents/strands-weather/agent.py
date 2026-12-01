"""Weather Agent on Strands, served with Strands' A2AServer. Strands (1.65, and 1.68, the latest) builds on
a2a-sdk 0.3, so this agent speaks A2A 0.3 only. It is here to check what a Ballerina A2A 1.0 client does with it.
The model is never called in that check, so the default model provider is left unconfigured.

Run: uv run --project ../../../a2a-v1-poc/a2a-toolkit-e2e/cross-framework-bal/strands python agent.py  (port 19603)
"""
import os

from strands import Agent, tool
from strands.multiagent.a2a import A2AServer

PORT = int(os.environ.get("PORT", "19603"))


@tool
def forecast(city: str) -> str:
    """Today's forecast for a city."""
    return f"{city}: 27°C, partly cloudy"


agent = Agent(name="Strands Weather Agent", description="Today's forecast for a city (Strands, A2A 0.3).",
              tools=[forecast], callback_handler=None)

if __name__ == "__main__":
    A2AServer(agent=agent, host="127.0.0.1", port=PORT).serve()
