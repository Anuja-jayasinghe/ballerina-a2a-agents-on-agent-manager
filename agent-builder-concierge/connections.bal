import ballerina/ai;

final ai:Wso2ModelProvider wso2ModelProvider = check ai:getDefaultModelProvider();

configurable string securedAgentToken = ?;
final ai:A2aToolKit securedScenarioAgent = check new ("http://localhost:19561", {auth: {token: securedAgentToken}});
configurable string amApiKey = ?;
final ai:A2aToolKit scenarioAgent1 = check new ("http://default-default.am-gateway.localhost:19080/scenario", headers = {"X-API-Key": amApiKey});
final ai:A2aToolKit currencyAgent = check new ("http://127.0.0.1:19601");
final ai:A2aToolKit packingAgent = check new ("http://127.0.0.1:19602");
