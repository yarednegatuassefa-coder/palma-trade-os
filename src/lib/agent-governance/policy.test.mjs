import test from "node:test";
import assert from "node:assert/strict";
import { evaluateAgentAction, validateAgentEvent } from "./policy.mjs";

const activeAgent = { status:"active", allowed_actions:["read_purchase_orders","prepare_purchase_order"], allowed_tools:["procurement.read","procurement.prepare"] };

test("permits an active agent's exact declared action and tool",()=>{
 assert.deepEqual(evaluateAgentAction({agent:activeAgent,actionName:"read_purchase_orders",toolName:"procurement.read"}),{allowed:true,reason:"allowlisted",riskSignals:{}});
});
test("blocks undeclared actions before execution",()=>{
 const result=evaluateAgentAction({agent:activeAgent,actionName:"approve_supplier_payment"});
 assert.equal(result.allowed,false);assert.equal(result.reason,"action_not_allowlisted");
 assert.equal(result.riskSignals.unauthorised_action,true);
});
test("blocks undeclared tools even when action is declared",()=>{
 const result=evaluateAgentAction({agent:activeAgent,actionName:"read_purchase_orders",toolName:"database.raw_sql"});
 assert.equal(result.allowed,false);assert.equal(result.reason,"tool_not_allowlisted");
 assert.equal(result.riskSignals.unexpected_tool,true);
});
test("fails closed for inactive or missing agents",()=>{
 assert.equal(evaluateAgentAction({agent:{...activeAgent,status:"suspended"},actionName:"read_purchase_orders"}).allowed,false);
 assert.equal(evaluateAgentAction({agent:null,actionName:"read_purchase_orders"}).allowed,false);
});
test("rejects malformed event types, action names and outcomes",()=>{
 assert.throws(()=>validateAgentEvent({eventType:"unknown_event",actionName:"do_thing",outcome:"success"}));
 assert.throws(()=>validateAgentEvent({eventType:"tool_call",actionName:"UPPERCASE",outcome:"success"}));
 assert.throws(()=>validateAgentEvent({eventType:"tool_call",actionName:"do_thing",outcome:"maybe"}));
});
