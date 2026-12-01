// The recorder: forwards every request to the agent unchanged and keeps a log of what went over the wire, so a test
// can check what a client sent (the operation, the ids, the configuration) as well as what it showed its model.
import ballerina/http;

isolated json[] wireLog = [];

isolated service class RecorderService {
    *http:Service;

    private final http:Client agent;

    isolated function init(string agentUrl) returns error? {
        // Long enough for the long-task scenarios; a stream stays open while the task works.
        self.agent = check new (agentUrl, timeout = 900, followRedirects = {enabled: false});
    }

    isolated resource function get debug/requests() returns json {
        lock {
            return wireLog.clone();
        }
    }

    isolated resource function delete debug/requests() {
        lock {
            wireLog.removeAll();
        }
    }

    isolated resource function 'default [string... path](http:Request request) returns http:Response|error {
        byte[] body = check request.getBinaryPayload();
        json logged = ();
        if body.length() > 0 {
            string|error text = string:fromBytes(body);
            json|error parsed = text is string ? text.fromJsonString() : text;
            logged = parsed is json ? parsed : (text is string ? text : "<binary>");
        }
        string? authorization = request.hasHeader("Authorization") ? check request.getHeader("Authorization") : ();
        lock {
            // `auth` says whether a credential came, not what it was: the agent checks it.
            wireLog.push({method: request.method, path: request.rawPath, body: logged.clone(),
                auth: authorization is string ? "present" : "none"});
        }
        if body.length() > 0 {
            request.setBinaryPayload(body, request.getContentType());
        }
        return self.agent->forward(request.rawPath, request);
    }
}
