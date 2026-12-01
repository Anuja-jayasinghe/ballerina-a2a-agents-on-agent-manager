# Ballerina A2A agents on WSO2 Agent Manager

Two [A2A](https://a2a-protocol.org/) 1.0 agents built with [`ballerina/a2a`](https://central.ballerina.io/ballerina/a2a)
0.8.0, laid out the way WSO2 Agent Manager hosts an **A2A Agent**: one port (9090), the agent card at
`/.well-known/agent-card.json`, and HTTP+JSON under `/rest` (where `a2a:RestListener` serves it by default).
The Agent Manager gateway does the authentication, so the listeners have none.

| Agent | Path | What it does |
|---|---|---|
| Weather Agent | `weather/` | Scripted forecasts for a few cities; asks which city when none is named. No model. |
| Scenario Agent | `scenario-agent/` | Scripted test agent on `ballerina/a2a` 1.0.0: questions, failures, streaming, long tasks (`sleep <n>`, `progress <n>`), optional bearer-JWT auth, and an optional request recorder. No model. |
| Trip Planner Agent | `trip-planner/` | Claude-backed day-trip planner; asks which city when none is named. Needs `ANTHROPIC_API_KEY`. |

Both build with their `Dockerfile` (Ballerina 2201.14; the platform's Ballerina buildpack supports 2201.13 only).

```bash
amctl agent create weather --subtype a2a-agent --port 9090 \
  --repo-url https://github.com/Anuja-jayasinghe/ballerina-a2a-agents-on-agent-manager \
  --repo-branch main --repo-path weather --build-type docker --dockerfile Dockerfile
```

Call them with any A2A 1.0 client through the gateway, for example Ballerina's `ai:A2aToolKit`:

```ballerina
final ai:A2aToolKit weather = check new ("<invoke-url>", headers = {"X-API-Key": apiKey});
```

Not supported here: JSON-RPC under `/rpc` (`ballerina/a2a` 0.8.0 has no JSON-RPC listener).

## Timeline

Every agent built for testing the Ballerina A2A work is kept here, so the history shows what was tested when.

| Date | Agent | Why |
|---|---|---|
| 2026-11-23 | `weather/`, `trip-planner/` | First agents on Agent Manager, on `ballerina/a2a` 0.8.0 |
| 2026-12-01 | `scenario-agent/` | Release test of `ballerina/a2a` 1.0.0 and `ai` 1.18.0: other frameworks' A2A clients calling a Ballerina agent, and the agent deployed on Agent Manager |
| 2026-12-01 | `tests/gateway-check/` | Checks the deployed scenario agent through the Agent Manager gateway with the released a2a and ai |
| 2026-12-01 | `agent-builder-concierge/` | Agent built in the Agent Builder app (merged `agent-builder`), calling remote agents over A2A and exposed as an A2A server |
| 2026-12-01 | `tests/python-client/` | Python a2a-sdk 1.x client calling the concierge's A2A server (made with Add Trigger -> A2A) |
| 2026-12-01 | `framework-agents/` | Agents built on other frameworks and served over A2A (ADK `to_a2a`, MAF `A2AExecutor`, Strands `A2AServer`), called by the Agent Builder concierge through Use Agent -> A2A Agent |
