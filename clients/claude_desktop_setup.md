# Connecting Claude Desktop & Internal Agents to Company Brain

## 1. Looker-managed MCP Server (Structured Metrics — OAuth 2.1 + PKCE)

1. In Looker **Admin > Authentication > Manage OAuth Clients**:
   - Open the **Application Library** tab, enable **Claude Desktop**, and copy its **Client ID** (or create a Custom Client with **Restrict to Group ID**).
2. In Looker **Admin > Platform > MCP**, enable only the required read-only tools:
   - `get_models`, `get_explores`, `get_explore`, `get_dimensions`, `get_measures`, `get_filters`, `get_parameters`, `get_field_value_suggestions`, `query`, `query_url`.
3. In **Claude Desktop**:
   - Navigate to **Settings > Connectors > Add custom connector**.
   - **Name:** `Looker (Company Brain)`
   - **URL:** `https://<LOOKER_INSTANCE_HOST>/mcp`
   - Under **Advanced settings**, enter the Looker OAuth **Client ID** and leave **OAuth client secret** blank (PKCE does not use a client secret).
   - Click **Add** and restart Claude Desktop. On first tool call, Claude opens your browser for interactive OAuth login (using your corporate IdP / Workforce Identity Federation).

> **Static OAuth Callback Ports for CLI Clients:** Looker requires exact redirect URI matches (no wildcards). When using Looker's pre-configured Application Library entries:
> - **Claude Code:** Keep `"callbackPort": 8080` in `.mcp.json` (or launch with `--callback-port 8080`).
> - **Gemini CLI:** Run `export OAUTH_CALLBACK_PORT=7777` before launching `gemini`.

## 2. BigQuery Hybrid Search MCP (Unstructured Retrieval — Identity Platform JWT)

- Point your agent host or MCP proxy at `https://<CLOUD_RUN_OR_LB_HOST>/mcp` using Streamable HTTP transport.
- Send the signed-in user's short-lived Google Identity Platform ID token in `Authorization: Bearer <IDENTITY_PLATFORM_ID_TOKEN>`.
- If Cloud Run IAM invoker enforcement is also enabled on the service, pass the caller's Google Cloud identity token in `X-Serverless-Authorization: Bearer <CLOUD_RUN_ID_TOKEN>` so it does not collide with the Identity Platform JWT in `Authorization`.
- Do **not** deploy Cloud IAP in front of MCP Toolbox (unsupported with MCP Authorization).

## 3. Recommended Agent System Prompt Snippet

Include these routing instructions in your agent host (Claude Project / internal orchestrator):

```text
You have access to two complementary Company Brain MCP servers:
1. `company_brain_search` (`search_company_knowledge`, `get_meeting_transcript_chunks`):
   Use for unstructured quotes, meeting transcript passages, summaries, and GitHub product docs.
2. `looker` (`get_explores`, `get_explore`, `get_dimensions`, `get_measures`, `query`):
   Use for governed counts, ARR, pipeline, decisions, action items, and Salesforce CRM rollups.

Workflow for cross-source questions:
- First search unstructured context with `search_company_knowledge` to retrieve relevant chunks
  and their canonical `meeting_id` and `sfdc_account_id` keys.
- Next pass those exact `meeting_id` or `sfdc_account_id` values as filters into the Looker
  `company_brain/meetings_crm_intelligence` Explore via `query`.
- Never write ad-hoc SQL or guess Salesforce metrics from transcript text alone.
```
