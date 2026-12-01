import ballerina/a2a;
import ballerina/ai;
import ballerina/test;
import ballerina/time;

// The agent's invoke URL on the gateway, such as http://default-default.am-gateway.localhost:19080/scenario
configurable string agentUrl = ?;
configurable string apiKey = ?;

isolated function toolkit(map<string> headers, decimal timeout = 300) returns ai:A2aToolKit|error =>
    new (agentUrl, clientConfig = {timeout}, headers = headers);

isolated function ask(ai:A2aToolKit kit, string request) returns string|error {
    isolated function (string) returns string|error f =
        <isolated function (string) returns string|error>kit.getTools()[0].caller;
    return f(request);
}

isolated function withKey() returns map<string> => {"X-API-Key": apiKey};

@test:Config {}
function testTheCardComesThroughTheGatewayWithItsUrlRewritten() returns error? {
    a2a:AgentCard card = check a2a:resolveAgentCard(agentUrl, withKey());
    test:assertEquals(card.name, "Scenario Agent");
    test:assertEquals(card.capabilities.streaming, true);
    string url = card.supportedInterfaces[0].url;
    test:assertTrue(url.startsWith(agentUrl), string `the card's interface is the gateway's address: ${url}`);
}

@test:Config {}
function testTheToolkitGetsAnAnswerThroughTheGateway() returns error? {
    ai:A2aToolKit kit = check toolkit(withKey());
    test:assertEquals(kit.getTools()[0].name, "askScenarioAgent");
    test:assertEquals(check ask(kit, "echo through the gateway"), "through the gateway");
    test:assertEquals(check ask(kit, "hello"), "direct: hello");
}

@test:Config {}
function testAStreamedAnswerComesThroughTheGatewayAsItHappens() returns error? {
    a2a:Client agent = check new (agentUrl, headers = withKey());
    time:Utc t0 = time:utcNow();
    stream<a2a:StreamResponse, a2a:Error?> events = check agent->sendStreamingMessage({
        message: {messageId: "gw-stream", role: a2a:ROLE_USER, parts: [{text: "stream"}]}
    });
    decimal[] arrivals = [];
    a2a:TaskState? last = ();
    check from a2a:StreamResponse event in events
        do {
            arrivals.push(time:utcDiffSeconds(time:utcNow(), t0));
            if event is a2a:TaskStatusUpdateEvent {
                last = event.status.state;
            }
        };
    test:assertEquals(last, a2a:TASK_STATE_COMPLETED);
    test:assertTrue(arrivals.length() >= 5, string `events: ${arrivals.length()}`);
    test:assertTrue(arrivals[arrivals.length() - 1] - arrivals[0] >= 0.5d,
            string `events arrived spread out, not buffered: ${arrivals.toString()}`);
}

@test:Config {}
function testALongTaskWithProgressCompletesThroughTheGateway() returns error? {
    a2a:Client agent = check new (agentUrl, headers = withKey(), clientConfig = {timeout: 60});
    time:Utc t0 = time:utcNow();
    stream<a2a:StreamResponse, a2a:Error?> events = check agent->sendStreamingMessage({
        message: {messageId: "gw-progress", role: a2a:ROLE_USER, parts: [{text: "progress 120"}]}
    });
    int updates = 0;
    a2a:TaskState? last = ();
    check from a2a:StreamResponse event in events
        do {
            if event is a2a:TaskStatusUpdateEvent {
                updates += 1;
                last = event.status.state;
            }
        };
    decimal took = time:utcDiffSeconds(time:utcNow(), t0);
    test:assertEquals(last, a2a:TASK_STATE_COMPLETED, string `after ${took} s`);
    test:assertTrue(took >= 119d, string `took ${took} s`);
    test:assertTrue(updates >= 20, string `progress updates: ${updates}`);
}

@test:Config {}
function testASilentLongTaskCompletesThroughTheGatewayWithKeepAlives() returns error? {
    // 90 s with no task updates: the listener's keep-alives hold the stream open through the gateway.
    ai:A2aToolKit kit = check toolkit(withKey(), timeout = 60);
    test:assertEquals(check ask(kit, "sleep 90"), "sleep done after 90 s");
}

@test:Config {}
function testFailuresAndQuestionsReachTheModelAsErrors() returns error? {
    ai:A2aToolKit kit = check toolkit(withKey());
    string|error failed = ask(kit, "boom");
    test:assertTrue(failed is error && failed.message().includes("scripted agent failure"),
            failed is error ? failed.message() : failed);
    string|error asked = ask(kit, "ask");
    test:assertTrue(asked is error && asked.message().includes("which one?"), asked is error ? asked.message() : asked);
}

// The gateway serves the card to anyone, as A2A expects of a public card, and refuses every call without a valid key.
// The card it serves declares no security scheme, so a client only learns that a key is needed from the 401.
@test:Config {}
function testAMissingOrWrongKeyIsRefusedByTheGateway() returns error? {
    foreach map<string> headers in [{}, {"X-API-Key": "not-the-key"}] {
        ai:A2aToolKit kit = check toolkit(headers);
        string|error reply = ask(kit, "echo hi");
        test:assertTrue(reply is error && reply.message().includes("401"), reply is error ? reply.message() : reply);
    }
}
