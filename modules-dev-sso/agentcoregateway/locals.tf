locals {
  # Extract region automatically from the Lambda ARN (e.g., "us-east-1")
  aws_region = split(":", var.interaction_lambda_arn)[3]

  existing_target_schema = [
    {
      name        = "UserLookUp___UserLookUp"
      description = "UPI-only lookup for bot verification. The contact flow alone performs phone lookup; never send phone. Call only after the caller heard the full character-by-character readback and then gave a separate clear Yes. Never call on the availability Yes or the capture turn. Maximum three confirmed UPI submissions. UserNotRegistered/InvalidIdentifier is a normal no-match. A returned record match is NOT verification on its own: the bot must then ask the caller's first name and compare it with the returned FirstName; only a name match verifies the caller. Never reveal the name on record."
      inputSchema = {
        type = "object"
        properties = {
          upi = {
            type        = "string"
            description = "Complete canonical AbbVie UPI, ASCII letters and digits only, exactly as read back and confirmed: same count, order, and leading zeros. Pass this field alone. Never send phone, a partial ID, a name, yes/no text, a placeholder, or an empty value."
          }
        }
        required = ["upi"]
      }
    }
  ]

  interaction_schema = [
    {
      name        = "Interaction"
      description = "Create a ServiceNow Interaction only immediately before a permitted Service Desk live-agent transfer (IE). The caller must be verified (phone match, or UPI lookup match plus passed first-name check) and both the held UPI and the Amazon Connect contact_id must be nonempty. Never use for HR, Field Force, LATAM Veeva/Medcom, unverified callers, TechSpot handoff, or Complete. Speak the branch transfer line first (none for silent branches such as non-LATAM Veeva/Medcom, where the flow plays it), call Interaction, wait for its result, then in the same turn call Escalate with the unchanged CallSummary and the returned URL. If prerequisites are missing or Interaction fails, skip it and continue the transfer with ScreenPopURL empty."
      inputSchema = {
        type = "object"
        properties = {
          contactId = {
            type        = "string"
            description = "Trusted Amazon Connect contact_id from call context, passed verbatim. Never invent or substitute another identifier."
          }
          description = {
            type        = "string"
            description = "The exact CallSummary that will be reused unchanged in the following Escalate call. One factual sentence of about 25 words; no passwords, PINs, codes, UPI value, placeholders, or vertical-bar character."
          }
          shortDescription = {
            type        = "string"
            description = "Fresh, concise factual title for the selected Service Desk transfer. Do not include credentials, codes, placeholders, or the vertical-bar character."
          }
          upi = {
            type        = "string"
            description = "Nonempty UPI held from the verified phone match, or from the UPI lookup after the first-name check passed. Never an unverified, caller-only, partial or invented value."
          }
        }
        required = [
          "contactId",
          "upi",
          "shortDescription",
          "description"
        ]
      }
    }
  ]
}
