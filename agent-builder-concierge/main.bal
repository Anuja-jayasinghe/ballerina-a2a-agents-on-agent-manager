import ballerina/a2a;
import ballerina/ai;
import ballerina/http;

listener ai:Listener travelConciergeListener = new (listenOn = check http:getDefaultListener());

service /travelConcierge on travelConciergeListener {
    resource function post chat(@http:Payload ai:ChatReqMessage request) returns ai:ChatRespMessage|error {
        string reply = check travelConcierge.run(request.message, request.sessionId);
        return {message: reply};
    }
}

configurable int travelConciergeA2aPort = 9096;
listener a2a:RestListener travelConciergeA2aListener = new (travelConciergeA2aPort);

final a2a:InMemoryTaskStore travelConciergeA2aTaskStore = new;

isolated class TravelConciergeA2aExecutor {
    *a2a:AgentExecutor;

    public isolated function execute(a2a:RequestContext context, a2a:TaskUpdater updater)
            returns a2a:Message|a2a:Error? {
        check updater.working();
        string query = string:'join(" ", ...from a2a:Part part in context.message.parts
                    select part?.text ?: "");
        string|ai:Error reply = travelConcierge.run(query, sessionId = updater.getContextId());
        if reply is ai:Error {
            return error a2a:InternalError(reply.message(), message = reply.message());
        }
        check updater.addArtifact([{text: reply}]);
        check updater.complete();
        return;
    }
}

@a2a:ServiceConfig {
    agentCard: {
        name: "Travel Concierge Agent",
        description: "An agent that works as Travel Concierge.",
        version: "1.0.0",
        skills: [
            {
                id: "trip-planning",
                name: "Trip planning",
                description: "plans a short trip, asking remote agents for facts it does not know",
                tags: []
            }
        ],
        defaultInputModes: ["text"],
        defaultOutputModes: ["text"],
        capabilities: {},
        supportedInterfaces: []
    }
}
isolated service on travelConciergeA2aListener {

    private final a2a:DefaultHandler handler = new (new TravelConciergeA2aExecutor(), taskStore = travelConciergeA2aTaskStore);

    isolated resource function post message\:send(a2a:Context context,
            a2a:SendMessageRequest request)
            returns a2a:Task|a2a:Message|a2a:Error {
        var response = self.handler.handleSendMessage(context, request);
        return response;
    }

    isolated resource function post message\:stream(a2a:Context context,
            a2a:SendMessageRequest request)
            returns stream<a2a:StreamResponse, a2a:Error?>|a2a:Error {
        var response = self.handler.handleSendStreamingMessage(context, request);
        return response;
    }

    isolated resource function get tasks/[string id]/subscribe(
            a2a:Context context, a2a:SubscribeToTaskRequest request)
            returns stream<a2a:StreamResponse, a2a:Error?>|a2a:Error {
        var response = self.handler.handleSubscribeToTask(context, request);
        return response;
    }

    isolated resource function get tasks/[string id](a2a:Context context,
            a2a:GetTaskRequest request)
            returns a2a:Task|a2a:Error {
        var response = self.handler.handleGetTask(context, request);
        return response;
    }

    isolated resource function get tasks(a2a:Context context, a2a:ListTasksRequest request)
            returns a2a:ListTasksResponse|a2a:Error {
        var response = self.handler.handleListTasks(context, request);
        return response;
    }

    isolated resource function post tasks/[string id]/cancel(a2a:Context context,
            a2a:CancelTaskRequest request)
            returns a2a:Task|a2a:Error {
        var response = self.handler.handleCancelTask(context, request);
        return response;
    }
}

