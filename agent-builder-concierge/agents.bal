import ballerina/ai;

final ai:Agent travelConcierge = check new (
    systemPrompt = {role: "Travel Concierge", instructions: string `Help the user plan a short trip. Use the remote agents you have for facts you do not know, and say which agent told you what.`}, model = wso2ModelProvider, tools = [securedScenarioAgent, scenarioAgent1, currencyAgent, packingAgent]
);
