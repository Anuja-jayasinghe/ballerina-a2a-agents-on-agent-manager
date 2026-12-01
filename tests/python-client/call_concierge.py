"""Calls the Agent Builder concierge over A2A with the Python a2a-sdk (1.x), streaming, and prints what arrives.
Run with any venv that has a2a-sdk>=1.0, for example: uv run --with "a2a-sdk[http-server]>=1.0" python call_concierge.py"""
import asyncio
import sys
import time

import httpx
from a2a.client import A2ACardResolver, ClientConfig, ClientFactory
from a2a.types import Message, Part, Role, SendMessageRequest

URL = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:9096"
REQUEST = sys.argv[2] if len(sys.argv) > 2 else (
    "Use the secured scenario agent tool with exactly the request: echo hello from a Python A2A client. "
    "Tell me its reply.")


async def main():
    async with httpx.AsyncClient(timeout=httpx.Timeout(10.0, read=180.0)) as http:
        card = await A2ACardResolver(httpx_client=http, base_url=URL).get_agent_card()
        print("card:", card.name, "| streaming:", card.capabilities.streaming,
              "|", [(i.protocol_binding, i.url) for i in card.supported_interfaces])
        client = ClientFactory(ClientConfig(httpx_client=http, streaming=True,
                                            supported_protocol_bindings=["HTTP+JSON", "JSONRPC"])).create(card)
        msg = Message(message_id="py-1", role=Role.ROLE_USER, parts=[Part(text=REQUEST)])
        t0 = time.monotonic()
        async for event in client.send_message(SendMessageRequest(message=msg)):
            print(f"{time.monotonic() - t0:6.1f}s", str(event)[:260].replace("\n", " "))


asyncio.run(main())
