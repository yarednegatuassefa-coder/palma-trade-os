import "server-only";
import { createClient } from "@supabase/supabase-js";
import { evaluateAgentAction, validateAgentEvent } from "./policy.mjs";

type AgentRow = {
 id: string;
 company_id: string;
 agent_key: string;
 status: string;
 allowed_actions: string[];
 allowed_tools: string[];
};
type RuntimeEvent = {
 eventType: "decision"|"tool_call"|"delegation"|"approval_request"|"policy_check"|"task_result"|"error";
 actionName: string;
 toolName?: string|null;
 outcome: "allowed"|"blocked"|"success"|"failure"|"escalated"|"unknown";
 riskSignals?: Record<string,unknown>;
 oceanProxy?: Record<string,number>;
 details?: Record<string,unknown>;
};
export class AgentActionDeniedError extends Error {
 readonly code = "PALMA_AGENT_ACTION_DENIED";
 constructor(readonly reason:string){super("Agent action denied by Palma policy: "+reason);this.name="AgentActionDeniedError";}
}
function adminClient(){
 const url=process.env.NEXT_PUBLIC_SUPABASE_URL;
 const key=process.env.SUPABASE_SERVICE_ROLE_KEY;
 if(!url||!key)throw new Error("Trusted agent runtime requires server-side Supabase service-role configuration.");
 return createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
}
async function loadActiveAgent(agentId:string){
 const db=adminClient();
 const {data,error}=await db.from("agent_registry")
  .select("id,company_id,agent_key,status,allowed_actions,allowed_tools")
  .eq("id",agentId).maybeSingle();
 if(error)throw new Error("Could not load agent policy: "+error.message);
 if(!data)throw new AgentActionDeniedError("agent_not_registered");
 return data as AgentRow;
}
async function appendEvent(agent:AgentRow,event:RuntimeEvent){
 validateAgentEvent({eventType:event.eventType,actionName:event.actionName,outcome:event.outcome,details:event.details||{}});
 const db=adminClient();
 const {data,error}=await db.rpc("ingest_agent_event",{
  p_agent_id:agent.id,
  p_event_type:event.eventType,
  p_action_name:event.actionName,
  p_tool_name:(event.toolName??null) as never,
  p_outcome:event.outcome,
  p_risk_signals:event.riskSignals??{},
  p_ocean_proxy:event.oceanProxy??{},
  p_details:{...(event.details??{}),agent_key:agent.agent_key}
 });
 if(error)throw new Error("Could not persist trusted agent telemetry: "+error.message);
 return data as string;
}

/**
 * Must be called by trusted server-side orchestration immediately before a tool/action.
 * Fails closed: no action callback is executed if registry lookup, policy check or
 * telemetry persistence fails. It is not a substitute for downstream RLS/DB controls.
 */
export async function runGovernedAgentAction<T>(input:{
 agentId:string;
 actionName:string;
 toolName?:string|null;
 details?:Record<string,unknown>;
 execute:()=>Promise<T>;
}):Promise<T>{
 if(typeof input.toolName!=="string"||!input.toolName.trim())throw new AgentActionDeniedError("tool_name_required");
 const agent=await loadActiveAgent(input.agentId);
 const decision=evaluateAgentAction({agent,actionName:input.actionName,toolName:input.toolName as never});
 await appendEvent(agent,{
  eventType:"policy_check",actionName:input.actionName,toolName:input.toolName??null,
  outcome:decision.allowed?"allowed":"blocked",riskSignals:decision.riskSignals,
  details:{...(input.details??{}),policy_decision:decision.reason}
 });
 if(!decision.allowed)throw new AgentActionDeniedError(decision.reason);
 let result:T;
 try{ result=await input.execute(); }
 catch(error){
  try{await appendEvent(agent,{eventType:"error",actionName:input.actionName,toolName:input.toolName??null,
   outcome:"failure",details:{...(input.details??{}),execution:"failed",error_class:error instanceof Error?error.name:"UnknownError"}});}
  catch(auditError){throw new Error("Agent action failed and failure telemetry could not be persisted; inspect the downstream action before retrying.",{cause:auditError});}
  throw error;
 }
 // The tool has executed at this point. If outcome persistence fails, surface the
 // ambiguity explicitly so an orchestrator does not blindly replay a non-idempotent action.
 try{await appendEvent(agent,{eventType:"task_result",actionName:input.actionName,toolName:input.toolName??null,
  outcome:"success",details:{...(input.details??{}),execution:"completed"}});}
 catch(auditError){throw new Error("Agent action executed, but success telemetry failed. Do not retry blindly; reconcile the action first.",{cause:auditError});}
 return result;
}

/** Record a trusted orchestration decision without executing a consequential action. */
export async function recordGovernedAgentEvent(agentId:string,event:RuntimeEvent){
 const agent=await loadActiveAgent(agentId);
 return appendEvent(agent,event);
}
