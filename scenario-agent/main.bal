// Scenario Agent: a scripted A2A agent on the released ballerina/a2a 1.0.0, for testing other A2A clients against
// a Ballerina agent, locally and on WSO2 Agent Manager. No model: each request text is a trigger.
//
//   echo <text>     completes with <text>
//   ask             asks "which one?" (INPUT_REQUIRED); the answer completes the task with the answer's text
//   auth            asks for authorization (AUTH_REQUIRED)
//   boom            fails ("scripted agent failure")
//   reject          rejects the request
//   slow            works for 8 seconds, then completes with "slow work finished"
//   stream          three artifacts, "chunk 1 ", "chunk 2 ", "chunk 3 ", 0.3 s apart
//   sleep <n>       works for n seconds with no updates, then completes with "sleep done after <n> s"
//   progress <n>    works for n seconds with a status update every 5 seconds, then completes
//   anything else   a direct message reply, "direct: <text>", with no task
//
// With `recorder = true` the agent listens on port + 1000 and a recorder on `port` forwards every request to it,
// keeping a log at /debug/requests (GET to read, DELETE to clear) of what went over the wire.
// With `jwtSecret` set, every call needs a bearer JWT signed with it (HS256, issuer "scenario-tests").
import ballerina/a2a;
import ballerina/http;
import ballerina/lang.runtime;
import ballerina/log;
import ballerina/uuid;

configurable int port = 9090;
configurable boolean recorder = false;
configurable string jwtSecret = "";
configurable string agentName = "Scenario Agent";
configurable string publicUrl = "";

final int agentPort = recorder ? port + 1000 : port;

final a2a:RestListener agentListener = check new (agentPort,
    auth = jwtSecret == "" ? () : [{jwtValidatorConfig: {issuer: "scenario-tests", signatureConfig: {secret: jwtSecret}}}],
    publicUrl = publicUrl == "" ? (recorder ? string `http://127.0.0.1:${port}` : ()) : publicUrl,
    keepAliveInterval = 15);

final a2a:AgentCard scenarioCard = {
    name: agentName,
    description: "A scripted A2A agent on ballerina/a2a 1.0.0, used to test A2A clients and frameworks against a "
        + "Ballerina agent",
    version: "1.0.0",
    skills: [
        {
            id: "script",
            name: "Script",
            description: "Follows fixed triggers: echo <text>, ask, auth, boom, reject, slow, stream, sleep <n>, "
                + "progress <n>; anything else gets a direct reply",
            tags: ["test", "ballerina"],
            examples: ["echo hello", "ask", "slow", "boom", "stream", "sleep 90", "progress 120"]
        }
    ],
    defaultInputModes: ["text"],
    defaultOutputModes: ["text"],
    capabilities: {},
    supportedInterfaces: []
};

isolated class ScenarioExecutor {
    *a2a:AgentExecutor;

    public isolated function execute(a2a:RequestContext context, a2a:TaskUpdater updater)
            returns a2a:Message|a2a:Error? {
        string text = textOf(context.message).trim();
        log:printInfo("Scenario request", taskId = updater.getTaskId(), contextId = updater.getContextId(),
                text = text, continuation = context.message?.taskId is string);
        // A message sent to an existing task answers its question.
        if context.message?.taskId is string {
            check updater.addArtifact([{text}]);
            return updater.complete();
        }
        if text.startsWith("echo ") {
            check updater.addArtifact([{text: text.substring(5)}]);
            return updater.complete();
        }
        match text {
            "ask" => {
                return updater.requireInput(agentMessage("which one?"));
            }
            "auth" => {
                return updater.requireAuth(agentMessage("please sign in to the calendar first"));
            }
            "boom" => {
                return updater.failed(agentMessage("scripted agent failure"));
            }
            "reject" => {
                return updater.reject(agentMessage("scripted rejection"));
            }
            "slow" => {
                check updater.working();
                runtime:sleep(8);
                check updater.addArtifact([{text: "slow work finished"}]);
                return updater.complete();
            }
            "stream" => {
                check updater.working();
                foreach int i in 1 ... 3 {
                    runtime:sleep(0.3);
                    check updater.addArtifact([{text: string `chunk ${i} `}]);
                }
                return updater.complete();
            }
        }
        if text.startsWith("sleep ") || text.startsWith("progress ") {
            int|error seconds = int:fromString(text.substring(<int>text.indexOf(" ") + 1).trim());
            if seconds is int && seconds > 0 {
                return longTask(updater, seconds, text.startsWith("progress "));
            }
        }
        return agentMessage(string `direct: ${text}`);
    }
}

// Works for `seconds`, a second at a time, so a cancel (which ends the task in the store) stops it at the next update.
isolated function longTask(a2a:TaskUpdater updater, int seconds, boolean reportProgress) returns a2a:Error? {
    check updater.working();
    foreach int elapsed in 1 ... seconds {
        runtime:sleep(1);
        if reportProgress && elapsed % 5 == 0 && elapsed < seconds {
            check updater.working(agentMessage(string `working: ${elapsed} of ${seconds} s`));
        }
    }
    check updater.addArtifact([{text: string `${reportProgress ? "progress" : "sleep"} done after ${seconds} s`}]);
    return updater.complete();
}

isolated function agentMessage(string text) returns a2a:Message =>
    {messageId: uuid:createType4AsString(), role: a2a:ROLE_AGENT, parts: [{text}]};

// The first text part is the request; later parts can be context a client adds, such as ADK's transcript of the
// conversation so far, and are not part of the trigger.
isolated function textOf(a2a:Message message) returns string {
    foreach a2a:Part part in message.parts {
        string? t = part?.text;
        if t is string {
            return t;
        }
    }
    return "";
}

function init() returns error? {
    check agentListener.attach(new AgentOperations(new a2a:DefaultHandler(new ScenarioExecutor()), scenarioCard));
    if recorder {
        http:Listener front = check new (port);
        check front.attach(check new RecorderService(string `http://127.0.0.1:${agentPort}`), "/");
        check front.'start();
        runtime:registerListener(front);
    }
    check agentListener.'start();
    runtime:registerListener(agentListener);
}
