import ballerina/ai;
import ballerina/http;

listener ai:Listener travelConciergeListener = new (listenOn = check http:getDefaultListener());

service /travelConcierge on travelConciergeListener {
    resource function post chat(@http:Payload ai:ChatReqMessage request) returns ai:ChatRespMessage|error {
        string reply = check travelConcierge.run(request.message, request.sessionId);
        return {message: reply};
    }
}
