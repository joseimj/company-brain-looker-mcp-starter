# Company Brain Starter: Looker MCP + BigQuery Hybrid Search + Shared ACLs

> **Disclaimer:** This repository is a reference blueprint provided "as-is" under the Apache 2.0 license for architectural evaluation and prototyping. It is not an officially supported Google Cloud product and is not covered by Google Cloud SLAs. Review all IAM, networking, and security controls with your security team before production deployment.

## Architecture Overview

This starter blueprint implements a secure, federated **"company brain"** pattern on Google Cloud combining:

1. **Unstructured hybrid retrieval (`bigquery/` + `mcp/` + `infra/`)**: BigQuery native `VECTOR_SEARCH` + `SEARCH()` with Reciprocal Rank Fusion (RRF) (GA), plus an optional `AI.SEARCH` (`mode => 'HYBRID'`, `rerank => TRUE`) Preview variant—served through Google's open-source [MCP Toolbox for Databases](https://github.com/googleapis/mcp-toolbox) deployed securely on **Cloud Run**.
2. **Per-user identity without shared credentials (`mcp/tools.yaml` + `clients/`)**:
   - **BigQuery Search MCP**: Validates incoming **Google Identity Platform** OIDC JWTs (`https://securetoken.google.com/<PROJECT_ID>`) via `mcpEnabled: true` and injects the cryptographically verified `email` claim into SQL via `authenticatedParameters` (so the LLM cannot spoof or alter the caller's identity).
   - **Looker-managed MCP Server (`https://<your-looker>/mcp`, GA)**: Uses native per-user **OAuth 2.1 + PKCE** registered under Looker **Admin > Authentication > Manage OAuth Clients**, inheriting each user's Looker roles, `user_attributes`, and row-level filters.
3. **Consistent row-level visibility across both paths (`bigquery/01_schema_and_indexes.sql` + `lookml/`)**: A single canonical BigQuery entitlement table (`meeting_acl_principals`) enforces identical meeting visibility in both the BigQuery hybrid search tool and Looker's `sql_always_where: EXISTS (...)` filter—preventing fan-out and avoiding Looker user-attribute list limits.
4. **Agent-ready LookML (`lookml/`)**: Clean granularity separation (`meetings`, `meeting_decisions`, `meeting_action_items`) joined via an upstream crosswalk (`meeting_account_map`) to Salesforce (`sfdc_accounts`, `sfdc_opportunities`) with explicit `primary_key: yes`, `relationship:`, `fields:` allowlisting, `description`, `synonyms`, and LookML unit tests.
5. **Optional Knowledge Catalog layer (`infra/knowledge_catalog.tf` + `knowledge_catalog/`)**: Connects Looker (Google Cloud core) metadata sync, Data Lineage (GA), Knowledge Catalog Remote MCP (`https://dataplex.googleapis.com/mcp`, GA), and a starter Context Set definition (Preview).

```text
User (Claude / IDE / Internal App)
  │
  ├──(1) Identity Platform JWT (Bearer) ──► Cloud Run: BigQuery Hybrid Search MCP (mcp-toolbox)
  │                                            └─ Verifies JWT via securetoken.google.com JWKS
  │                                            └─ Injects verified `email` via authenticatedParameters
  │                                            └─ Runs VECTOR_SEARCH + SEARCH() RRF + meeting_acl_principals
  │                                            └─ Returns chunks + canonical (meeting_id, sfdc_account_id)
  │
  ├──(2) Looker OAuth 2.1 + PKCE ─────────► Looker-managed MCP Server (https://<looker>/mcp)
  │                                            └─ Enforces LookML sql_always_where EXISTS(meeting_acl_principals)
  │                                            └─ Joins meeting_account_map -> Salesforce (Symmetric Aggregates)
  │                                            └─ Returns governed ARR, pipeline, decisions & action items
  │
  └──(3) Google OAuth (optional) ─────────► Knowledge Catalog Remote MCP (https://dataplex.googleapis.com/mcp)
                                               └─ Discovers BigQuery tables, Looker Explores, lineage & Context Sets
```

## Quick Start

### Prerequisites
- Google Cloud project with Billing enabled, BigQuery, Cloud Run, Secret Manager, and Vertex AI APIs (Terraform enables them automatically).
- Terraform `>= 1.6`, `gcloud`, `bq`, `python3`, `jq`.
- Looker (Google Cloud core) or Looker-hosted Looker (original) on release `26.20+` for Looker-managed MCP Server.

### 1. Validate the repository locally
```bash
make validate
```

### 2. Configure Terraform variables
```bash
cp infra/terraform.tfvars.example infra/terraform.tfvars
# Edit infra/terraform.tfvars with your project_id, identity_platform_project_id,
# region, dataset_id, and looker_base_url.
```

### 3. Deploy infrastructure & BigQuery tables
```bash
make tf-init
make tf-plan
make tf-apply
```

### 4. Create BigQuery embedding model, indexes, and (optional) synthetic test data
Replace `${PROJECT_ID}`, `${DATASET_ID}`, and `${BQ_CONNECTION_ID}` (output from Terraform) and run:
```bash
make bq-init PROJECT_ID=<your-project> DATASET_ID=company_brain BQ_LOCATION=US BQ_CONNECTION_ID=<your-connection>
make bq-seed PROJECT_ID=<your-project> DATASET_ID=company_brain
make bq-verify-acls PROJECT_ID=<your-project> DATASET_ID=company_brain
```

### 5. Configure Looker & LookML
1. Import the files in `lookml/` into your Looker Git project, update `lookml/manifest.lkml` with your BigQuery project/dataset and connection name, and deploy to production.
2. In Looker **Admin > Platform > MCP**, enable only the required read-only tools (`get_models`, `get_explores`, `get_explore`, `get_dimensions`, `get_measures`, `get_filters`, `get_parameters`, `get_field_value_suggestions`, `query`, `query_url`).
3. In Looker **Admin > Authentication > Manage OAuth Clients**, enable your MCP clients from the **Application Library** (e.g., Claude Desktop, Claude Code, Cursor, Gemini CLI) or register a Custom Client with **Restrict to Group ID**.

### 6. Smoke test end-to-end authentication & ACL isolation
```bash
export MCP_SEARCH_URL="$(terraform -chdir=infra output -raw cloud_run_service_url)"
./scripts/smoke_test.sh
```

## Security Design Notes

- **Zero shared end-user credentials:** Looker MCP uses per-user OAuth 2.1 + PKCE; BigQuery Search MCP validates per-user Google Identity Platform JWTs (`iss`, `aud`, JWKS signature, `exp`) on every request (`mcpEnabled: true`).
- **Prompt-injection & unverified-email resistant ACLs:** Both `caller_email` (`email`) and `caller_email_verified` (`email_verified`, restricted via `allowedValues: [true]`) are bound via `authServices` on parameters in `mcp/tools.yaml`. MCP Toolbox strips authenticated parameters from the LLM tool schema, rejecting unverified accounts before a BigQuery job even starts. Ensure Identity Platform restricts sign-in to your corporate IdP (SAML/OIDC) or enforces verified corporate domains via Blocking Functions.
- **Read-only & cost-bounded BigQuery source:** `writeMode: blocked`, `allowedDatasets` scoped strictly to the company-brain dataset, `maximumBytesBilled: 1073741824` (1 GB), `sqlCommenter: true`, explicit MCP `readOnlyHint: true` tool annotations, and a least-privilege Cloud Run service account with dataset-scoped `roles/bigquery.dataViewer`.
- **Fail-closed LookML ACLs:** `sql_always_where` rejects `NULL` or empty email attributes (`NULLIF(TRIM(...), '')`) and strips single quotes, so misconfigured users see zero meetings rather than all meetings. Verify Looker's `email` user attribute remains admin/IdP-managed (`user_can_edit: false`).
- **No Row Access Policy conflict on Vector Indexes:** BigQuery disables `STORING` columns in vector indexes on tables with Row Access Policies; enforcing entitlements via the shared `meeting_acl_principals` table preserves vector index performance and Looker query caching while keeping both paths 100% consistent.
- **Cloud Run ingress & DNS-rebinding defense:** Defaults to `INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER` with pinned container tags, `--allowed-hosts`, `--allowed-origins`, and `TOOLBOX_URL` for OAuth Protected Resource Metadata. If also enforcing Cloud Run IAM (`roles/run.invoker`), clients pass the Cloud Run ID token in `X-Serverless-Authorization` so it does not collide with the Identity Platform JWT in `Authorization`. Do **not** place Cloud IAP in front of MCP Toolbox (unsupported with MCP Auth).
