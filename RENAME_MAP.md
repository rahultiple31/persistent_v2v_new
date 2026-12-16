# RENAME_MAP: v2v-dev → prod-us names

The naming rule from `PROD_US_SCOPE.md` section 2 is applied to **AWS resource names, tags and display names only**:

| From | To |
|---|---|
| `BTSGSD-V2V-US-*` | `BTSGSD-PROD-US-*` |
| `BTSGSD-V2V-LATAM-*` | `BTSGSD-PROD-LATAM-*` |
| `btsgsd-v2v-us-*` | `btsgsd-prod-us-*` |
| `dev` used as an environment marker | `prod` |

**Not renamed:**
- Terraform addresses, variable names, and file or folder paths.
- Model IDs.
- Contact-attribute keys such as `V2V_agentLanguage`.
- The S3 lifecycle rule ID `V2VDeletePolicy`. It is a rule ID, not a resource name, and the existing voicemail Lambdas don't depend on it.
- Resources that already exist in prod: the 17 Lambdas, the security groups, and the Connect instance `btsgsd-prod-us-east-1`.

"Lookup" in a table below means prod-us reads the resource by that name and does not create it.

## Layer 2: Foundation
| Type | Dev name | Prod name |
|---|---|---|
| DynamoDB table | `BTSGSD-V2V-US-queueInfo` | `BTSGSD-PROD-US-queueInfo` |
| Log group | `/aws/lex/BTSGSD-V2V-US-yesNo` | `/aws/lex/BTSGSD-PROD-US-yesNo` |
| Log group | `/aws/lex/BTSGSD-V2V-US-customerQueueFlowBot` | `/aws/lex/BTSGSD-PROD-US-customerQueueFlowBot` |
| Log group | `/aws/connect/BTSGSD-V2V-US-ai-agent-logs` | `/aws/connect/BTSGSD-PROD-US-ai-agent-logs` |
| S3 bucket | `btsgsd-v2v-us-connect-reporting-bucket` | `btsgsd-prod-us-connect-reporting-bucket` |
| KMS alias | `alias/btsgsd-v2v-us-connect-reporting-bucket` | `alias/btsgsd-prod-us-connect-reporting-bucket` |
| S3 bucket | `btsgsd-v2v-us-voicemail-recording` | `btsgsd-prod-us-voicemail-recording` |
| S3 bucket | `btsgsd-v2v-us-voicemail-transcript` | `btsgsd-prod-us-voicemail-transcript` |
| KMS alias | `alias/BTSGSD-V2V-US-voicemail` | `alias/BTSGSD-PROD-US-voicemail` |
| KMS alias | `alias/BTSGSD-V2V-US-voicemail-kinesis` | `alias/BTSGSD-PROD-US-voicemail-kinesis` |
| Kinesis stream | `BTSGSD-V2V-US-voiceMail` | `BTSGSD-PROD-US-voiceMail` |
| IAM policy | `BTSGSD-V2V-US-ctr-reporting-policy` | `BTSGSD-PROD-US-ctr-reporting-policy` |
| Lambda layer (lookup) | `BTSGSD-V2V-US-VMX3-Python-Layer` | `BTSGSD-PROD-US-VMX3-Python-Layer` |
| IAM role (lookup) | `BTSGSD-V2V-US-voicemail-lambdaRole` | `BTSGSD-PROD-US-voicemail-lambdaRole` |
| IAM policy (only if the role is created) | `BTSGSD-V2V-US-voicemail-lambdaRole_customerManaged` | `BTSGSD-PROD-US-voicemail-lambdaRole_customerManaged` |

## Layer 4: AI agent (D2)
| Type | Dev name | Prod name |
|---|---|---|
| AI agent | `BTSGSD-V2V-US-SupportAgent` | `BTSGSD-PROD-US-SupportAgent` |
| AI prompt | `BTSGSD-V2V-US-SupportAgent-prompt` | `BTSGSD-PROD-US-SupportAgent-prompt` |

## Layer 5b: EventBridge rules
| Type | Dev name | Prod name |
|---|---|---|
| EventBridge rule | `BTSGSD-V2V-US-voicemail-PackagerRule` | `BTSGSD-PROD-US-voicemail-PackagerRule` |
| EventBridge rule | `BTSGSD-V2V-US-voicemail-TranscriberRule` | `BTSGSD-PROD-US-voicemail-TranscriberRule` |
| EventBridge rule | `BTSGSD-V2V-US-voicemail-TranscribeErrorHandlerRule` | `BTSGSD-PROD-US-voicemail-TranscribeErrorHandlerRule` |

The scope lists the last rule as `voicemail-TranscribeErrorHandler`. The module has always named it `...TranscribeErrorHandlerRule`, and that name is kept.

## Layer 6: Lex
| Type | Dev name | Prod name |
|---|---|---|
| Lex bot | `BTSGSD-V2V-US-yesNo` | `BTSGSD-PROD-US-yesNo` |
| Lex bot | `BTSGSD-V2V-US-customerQueueFlowBot` | `BTSGSD-PROD-US-customerQueueFlowBot` |
| Lex alias (both bots above) | `BTSGSD-V2V-US-DEV` | `BTSGSD-PROD-US-PROD` |
| Lex bot | `BTSGSD-V2V-US-IT-Support_Agent` | `BTSGSD-PROD-US-IT-Support_Agent` |
| Lex alias | `btsgsd-alias-dev-sso` | `btsgsd-alias-prod-sso` |

## Layer 7: Connect configuration (prefix `BTSGSD-V2V` → `BTSGSD-PROD`)
| Type | Dev name | Prod name |
|---|---|---|
| Queue | `BTSGSD-V2V-US-MAIN-QUEUE` | `BTSGSD-PROD-US-MAIN-QUEUE` |
| Queue | `BTSGSD-V2V-US-OUT-QUEUE` | `BTSGSD-PROD-US-OUT-QUEUE` |
| Queue | `BTSGSD-V2V-US-VM-QUEUE` | `BTSGSD-PROD-US-VM-QUEUE` |
| Queue | `BTSGSD-V2V-LATAM-MAIN-QUEUE` | `BTSGSD-PROD-LATAM-MAIN-QUEUE` |
| Queue | `BTSGSD-V2V-LATAM-OUT-QUEUE` | `BTSGSD-PROD-LATAM-OUT-QUEUE` |
| Routing profile | `BTSGSD-V2V-US-AGENT-RP` | `BTSGSD-PROD-US-AGENT-RP` |
| Routing profile (D3) | `BTSGSD-V2V-LATAM-AGENT-RP` | `BTSGSD-PROD-LATAM-AGENT-RP` |
| Routing profile (D3) | `BTSGSD-V2V-VM-AGENT-RP` | `BTSGSD-PROD-VM-AGENT-RP` |
| Hours of operation | `BTSGSD-V2V-HoursOfOperation_EN_ES_PT` | `BTSGSD-PROD-HoursOfOperation_EN_ES_PT` |

The agent statuses, security profiles, the `MOH_30SEC` prompt and the quick connects keep their names, which contain no V2V or dev marker.

## Layer 8: Data tables (each is a CloudFormation stack)
| Type | Dev name | Prod name |
|---|---|---|
| Data table | `BTSGSD-V2V-US-PROMPT-DATATABLE` | `BTSGSD-PROD-US-PROMPT-DATATABLE` |
| Stack | `BTSGSD-V2V-US-SurveyDataTable` | `BTSGSD-PROD-US-SurveyDataTable` |
| Data table | `BTSGSD-V2V-US-BTSGSD-CustomerNumber` | `BTSGSD-PROD-US-BTSGSD-CustomerNumber` |
| Stack | `BTSGSD-V2V-US-BTS-GSD-CustomerNumber` | `BTSGSD-PROD-US-BTS-GSD-CustomerNumber` |
| Data table and stack | `BTSGSD-V2V-US-CustomerNumberDataTable` | `BTSGSD-PROD-US-CustomerNumberDataTable` |
| Data table and stack | `BTSGSD-V2V-US-TopLevelBlockerMessage` | `BTSGSD-PROD-US-TopLevelBlockerMessage` |

## Layer 9: Voicemail (VMX3)
| Type | Dev name | Prod name |
|---|---|---|
| Flow module | `BTSGSD-V2V-US-VMX3_Main_VM_Module` | `BTSGSD-PROD-US-VMX3_Main_VM_Module` |
| Contact flow | `BTSGSD-V2V-US-VMX3_Basic_Task_Flow` | `BTSGSD-PROD-US-VMX3_Basic_Task_Flow` |
| Contact flow | `BTSGSD-V2V-US-VMX3_Guided_Task_Flow` | `BTSGSD-PROD-US-VMX3_Guided_Task_Flow` |
| View | `BTSGSD-V2V-US-Voicemail Task View` | `BTSGSD-PROD-US-Voicemail Task View` |

## Layer 10: AI tools (D1)
| Type | Dev name | Prod name |
|---|---|---|
| Gateway stack | `BTSGSD-V2V-US-AgentCore-DefaultGateway` | `BTSGSD-PROD-US-AgentCore-DefaultGateway` |
| Gateway | `BTSGSD-V2V-US-gateway-quick-start` | `BTSGSD-PROD-US-gateway-quick-start` |
| IAM role | `BTSGSD-V2V-US-agentcore-default-gateway-role` | `BTSGSD-PROD-US-agentcore-default-gateway-role` |
| Gateway target | `BTSGSD-V2V-US-snow-userlookup` | `BTSGSD-PROD-US-snow-userlookup` |
| Gateway target | `BTSGSD-V2V-US-snow-interaction` | `BTSGSD-PROD-US-snow-interaction` |
| Gateway target | `BTSGSD-V2V-US-nexthink-handoff` | `BTSGSD-PROD-US-nexthink-handoff` |
| Integration stack | `BTSGSD-V2V-US-Connect-SNOW-MCP-Integration` | `BTSGSD-PROD-US-Connect-SNOW-MCP-Integration` |
| Integration display name | `BTSGSD-V2V-US-btsgsd_SNOW` | `BTSGSD-PROD-US-btsgsd_SNOW` |

The gateway target names come from `modules-prod/agentcore_gateway`; they were already prod names in that module.

## Layer 11: Views
| Type | Dev name | Prod name |
|---|---|---|
| View | `BTSGSD-V2V-US-Customer Details` | `BTSGSD-PROD-US-Customer Details` |
| View | `BTSGSD-V2V-US-Customer Information` | `BTSGSD-PROD-US-Customer Information` |

## Layer 12: Contact flows
| Type | Dev name | Prod name |
|---|---|---|
| Contact flow | `BTSGSD-V2V-US-Views` | `BTSGSD-PROD-US-Views` |
| Contact flow | `BTSGSD-V2V-US-SurveyFlow` | `BTSGSD-PROD-US-SurveyFlow` |
| Contact flow | `BTSGSD-V2V-US-CustomerQueueFlow` | `BTSGSD-PROD-US-CustomerQueueFlow` |
| Contact flow (D7) | `BTSGSD-V2V-US-OutboundWhisperFlow` | `BTSGSD-PROD-US-OutboundWhisperFlow` |
| Contact flow | `BTSGSD-V2V-US-AgentToAgentTransferFlow` | `BTSGSD-PROD-US-AgentToAgentTransferFlow` |
| Contact flow | `BTSGSD-V2V-US-Main-IB-Flow` | `BTSGSD-PROD-US-Main-IB-Flow` |

**Display labels inside the flow exports** (designer labels only; flow behaviour is unchanged):

| File | Old label | New label |
|---|---|---|
| `modules-prod/btsgsd-Main-IB-Flow/assets/BTSGSD-Main-IB-Flow.json` | `btsgsd-IT-Support_Agent-dev` | `btsgsd-IT-Support_Agent-prod` |
| (same file) | `silence_guard-dev` | `silence_guard-prod` |
| (same file) | `conversionOfQueueMetrics-dev` | `conversionOfQueueMetrics-prod` |
| (same file) | `UpdateSessionAttributes-dev` | `UpdateSessionAttributes-prod` |
| (same file) | description "…for the V2V Connect instance." | "…for the PROD Connect instance." |
| `modules-prod/aiagent_survey_flow/assets/BTSGSD-AIAgent-SurveyFlow.json` | `VMX3-VoicemailTimestamper (V2V)` | `VMX3-VoicemailTimestamper (PROD)` |

**Names used by the CustomerQueueFlow resolver** (export name → prod resource it looks up):

| Name in the export | Prod resource |
|---|---|
| `VMX3_Main_VM_Module_btsgsd-prod-us-east-1` | `BTSGSD-PROD-US-VMX3_Main_VM_Module` |
| `BTSGSD-Survey-DataTable` | `BTSGSD-PROD-US-PROMPT-DATATABLE` |
| `BTSGSD-SSO-US-yesNo` | `BTSGSD-PROD-US-yesNo` |
| `BTSGSD-SSO-US-customerQueueFlowBot` | `BTSGSD-PROD-US-customerQueueFlowBot` |
| `BTSGSD-SSO-US-PROD` (alias) | `BTSGSD-PROD-US-PROD` |

## Layer 13: Monitoring
| Type | Dev name | Prod name |
|---|---|---|
| SNS topic | `BTSGSD-V2V-US-alerts` | `BTSGSD-PROD-US-alerts` |
| Alarm name suffix | `-v2v` | `-prod` |
| Alarm labels | `...-dev`, `btsgsd-dev-us-east-1-...` | `...-prod`, `btsgsd-prod-us-east-1-...` |
| Alarm labels | `BTSGSD-DEV-SSO-<queue>` | `BTSGSD-PROD-SSO-<queue>` |

The watched Lambdas are the existing prod Lambdas (`BTSGSD-PROD-US-*`), so their names are used exactly as they are.

## Tags
- `Environment = prod`. This comes from the existing prod-us `common_tags`.
- `Application = BTSGSD-PROD-US` on every new resource. Dev used `BTSGSD-V2V-US`.
