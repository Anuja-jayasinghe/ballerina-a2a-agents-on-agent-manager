"""Packing Agent on Microsoft Agent Framework, served over A2A 1.0 (JSON-RPC and HTTP+JSON) with its A2AExecutor.

An `Agent` with a real `packing_list` tool. No model key is available for this test, so the chat client is scripted:
it reads a city and a number of days from the request, calls the tool, and words the tool's result. The agent, the
tool call and the A2A executor are MAF's own; the server routes are a2a-sdk 1.x's.

Run: uv run --project ../../../a2a-v1-poc/a2a-toolkit-e2e/cross-framework-bal/maf python agent.py  (port 19602)
"""
import os
import re
import uuid

import uvicorn
from a2a.server.request_handlers import DefaultRequestHandler
from a2a.server.routes import create_agent_card_routes, create_jsonrpc_routes, create_rest_routes
from a2a.server.tasks import InMemoryTaskStore
from a2a.types import AgentCapabilities, AgentCard, AgentInterface, AgentSkill
from agent_framework import Agent, BaseChatClient, ChatResponse, Content, Message
from agent_framework._tools import FunctionInvocationLayer
from agent_framework_a2a import A2AExecutor
from starlette.applications import Starlette

PORT = int(os.environ.get("PORT", "19602"))
BASE = f"http://127.0.0.1:{PORT}"

CLIMATE = {"kandy": "mild and rainy in the evenings", "colombo": "hot and humid", "galle": "sunny and breezy",
           "ella": "cool, with misty mornings", "nuwara eliya": "cold at night"}


def packing_list(city: str, days: int) -> str:
    """Builds a packing list for a trip.

    Args:
        city: Where the trip goes.
        days: How many days the trip lasts.
    """
    weather = CLIMATE.get(city.lower(), "mixed")
    items = [f"{days} sets of clothes", "comfortable walking shoes", "a reusable water bottle"]
    if "rain" in weather:
        items.append("a compact umbrella")
    if "cold" in weather or "cool" in weather:
        items.append("a warm layer")
    if "sun" in weather or "hot" in weather:
        items += ["sunscreen", "a hat"]
    return f"For {days} days in {city.title()} ({weather}): " + ", ".join(items) + "."


class ScriptedChatClient(FunctionInvocationLayer, BaseChatClient):
    """Stands in for a model: calls `packing_list` for a trip request, then words the result."""

    async def _inner_get_response(self, *, messages, stream, options, **kwargs):
        last = messages[-1]
        for c in last.contents:
            if c.type == "function_result":
                return ChatResponse(messages=[Message(role="assistant", contents=[
                    f"{c.result} (Packing Agent on Microsoft Agent Framework)"])])
        text = last.text or ""
        days = int((re.search(r"(\d+)\s*(?:-\s*)?days?", text) or [None, "3"])[1])
        city = next((c for c in CLIMATE if c in text.lower()), None)
        if not city:
            m = re.search(r"\b(?:in|to|for)\s+([A-Z][a-z]+)", text)
            city = m[1] if m else None
        if not city:
            return ChatResponse(messages=[Message(role="assistant", contents=[
                "Tell me the city and how many days, for example: packing for 3 days in Kandy."])])
        call = Content.from_function_call(call_id=str(uuid.uuid4()), name="packing_list",
                                          arguments={"city": city, "days": days})
        return ChatResponse(messages=[Message(role="assistant", contents=[call])])


agent = Agent(client=ScriptedChatClient(), name="Packing Agent",
              instructions="Build packing lists with the packing_list tool.", tools=[packing_list])

card = AgentCard(
    name="Packing Agent",
    description="Builds a packing list for a trip: give it a city and a number of days.",
    version="1.0.0",
    default_input_modes=["text"],
    default_output_modes=["text"],
    capabilities=AgentCapabilities(streaming=True),
    supported_interfaces=[AgentInterface(url=f"{BASE}/rpc", protocol_binding="JSONRPC", protocol_version="1.0"),
                          AgentInterface(url=BASE, protocol_binding="HTTP+JSON", protocol_version="1.0")],
    skills=[AgentSkill(id="packing", name="Packing list", description="What to pack for a trip to a city",
                       tags=["travel"], examples=["packing for 3 days in Kandy"])],
)

handler = DefaultRequestHandler(agent_executor=A2AExecutor(agent, stream=False), task_store=InMemoryTaskStore(),
                                agent_card=card)
app = Starlette(routes=create_agent_card_routes(card) + create_jsonrpc_routes(handler, rpc_url="/rpc")
                + create_rest_routes(handler))

if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=PORT)
