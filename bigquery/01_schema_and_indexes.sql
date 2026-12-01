-- ============================================================================
-- Company Brain: BigQuery Native Schema, Entitlements, and Hybrid Search DDL
-- Launch stage: GA (BigQuery tables, VECTOR_SEARCH, Vector Index, SEARCH(), Search Index)
--
-- Placeholders substituted by `make bq-init`:
--   __PROJECT_ID__       GCP project ID
--   __DATASET_ID__       BigQuery dataset ID (e.g., company_brain)
--   __BQ_CONNECTION_ID__ Cloud Resource connection (e.g., us.vertex_ai_conn)
--   __EMBEDDING_MODEL__  Vertex AI embedding model (e.g., text-embedding-005)
-- ============================================================================

-- 1. Remote Vertex AI Embedding Model (used for query-time & batch embeddings)
CREATE MODEL IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.text_embedding_model`
REMOTE WITH CONNECTION `__PROJECT_ID__.__BQ_CONNECTION_ID__`
OPTIONS (
  ENDPOINT = '__EMBEDDING_MODEL__'
);

-- 2. Structured Meeting Header Table (1 row per meeting; exposed to Looker)
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.meetings` (
  meeting_id STRING NOT NULL,
  title STRING,
  meeting_started_at TIMESTAMP NOT NULL,
  meeting_date DATE NOT NULL,
  duration_minutes INT64,
  meeting_type STRING,            -- e.g., 'customer_call', 'qbr', 'internal_sync'
  organizer_email STRING,
  summary_text STRING,
  source_system STRING,           -- e.g., 'google_meet', 'gong', 'zoom'
  source_url STRING,
  is_confidential BOOL DEFAULT FALSE,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP(),
  PRIMARY KEY (meeting_id) NOT ENFORCED
)
PARTITION BY meeting_date
CLUSTER BY meeting_type, meeting_id;

-- 3. Meeting Decisions (1:N from meetings; clean grain for Looker Symmetric Aggregates)
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.meeting_decisions` (
  decision_id STRING NOT NULL,
  meeting_id STRING NOT NULL,
  decision_date DATE NOT NULL,
  decision_summary STRING NOT NULL,
  owner_email STRING,
  status STRING,                  -- e.g., 'agreed', 'revisited', 'superseded'
  PRIMARY KEY (decision_id) NOT ENFORCED
)
PARTITION BY decision_date
CLUSTER BY meeting_id, status;

-- 4. Meeting Action Items (1:N from meetings)
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.meeting_action_items` (
  action_item_id STRING NOT NULL,
  meeting_id STRING NOT NULL,
  created_date DATE NOT NULL,
  due_date DATE,
  description STRING NOT NULL,
  assignee_email STRING,
  status STRING,                  -- e.g., 'open', 'in_progress', 'completed', 'cancelled'
  PRIMARY KEY (action_item_id) NOT ENFORCED
)
PARTITION BY created_date
CLUSTER BY status, meeting_id;

-- 5. Canonical Single-Source-of-Truth Entitlement Table (Shared by Search MCP & Looker)
--    Best practice for lowest query latency: flatten IdP / Google Group / Okta group
--    memberships into canonical lowercased principal_id (email) during ETL ingestion.
--    (See optional `principal_group_memberships` table below if you also track groups.)
--    Note: Intentionally NOT using BigQuery Row Access Policies on `knowledge_chunks` so
--    vector index STORING(...) pre-filter columns remain active.
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.meeting_acl_principals` (
  meeting_id STRING NOT NULL,
  principal_id STRING NOT NULL,   -- Lowercased canonical corporate email from IdP / Identity Platform
  grant_source STRING,            -- e.g., 'attendee', 'organizer', 'group:exec-staff'
  granted_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP(),
  PRIMARY KEY (meeting_id, principal_id) NOT ENFORCED
)
CLUSTER BY principal_id, meeting_id;

-- Optional helper table if your ingestion pipeline expands corporate groups inside BigQuery
-- (run scheduled MERGE from group grants + principal_group_memberships into meeting_acl_principals):
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.principal_group_memberships` (
  group_id STRING NOT NULL,       -- e.g., 'group:exec-staff@example.com'
  principal_id STRING NOT NULL,   -- Lowercased canonical user email
  synced_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP(),
  PRIMARY KEY (group_id, principal_id) NOT ENFORCED
)
CLUSTER BY principal_id, group_id;

-- 6. Upstream Entity Resolution Crosswalk: Meetings <-> Salesforce Accounts
--    Populated in ETL/Dataform using attendee email domains, calendar invites, and CRM rules.
--    Avoids fragile fuzzy regex joins inside LookML.
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.meeting_account_map` (
  meeting_id STRING NOT NULL,
  sfdc_account_id STRING NOT NULL, -- 18-character case-safe Salesforce Account Id
  match_method STRING,             -- e.g., 'calendar_domain', 'crm_event_what_id', 'manual'
  confidence_score FLOAT64,
  is_primary_account BOOL DEFAULT TRUE,
  PRIMARY KEY (meeting_id, sfdc_account_id) NOT ENFORCED
)
CLUSTER BY sfdc_account_id, meeting_id;

-- 7. Unstructured Corpus Chunks (Transcripts + GitHub Product Docs)
--    NEVER joined into Looker metric Explores; queried exclusively by the Search MCP.
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks` (
  chunk_id STRING NOT NULL,
  source_type STRING NOT NULL,     -- 'meeting_transcript', 'meeting_summary', 'github_doc'
  meeting_id STRING,               -- Populated for meeting chunks; NULL for GitHub docs
  sfdc_account_id STRING,          -- Denormalized primary 18-char SFDC Account Id for entity linking
  doc_uri STRING,                  -- Source URL / GitHub path
  doc_title STRING,
  speaker_name STRING,
  chunk_index INT64,
  chunk_date DATE NOT NULL,
  chunk_text STRING NOT NULL,
  is_public_internal BOOL DEFAULT FALSE, -- TRUE for company-wide GitHub product docs
  embedding ARRAY<FLOAT64>,        -- 768-dim vector from text-embedding-005
  PRIMARY KEY (chunk_id) NOT ENFORCED
)
PARTITION BY chunk_date
CLUSTER BY source_type, meeting_id;

-- 8. Salesforce Curated Tables (replace with views over your Fivetran/BQ DTS Salesforce tables)
CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.sfdc_accounts` (
  account_id STRING NOT NULL,      -- 18-char Salesforce Account Id
  account_name STRING,
  industry STRING,
  account_tier STRING,
  arr_usd FLOAT64,
  owner_email STRING,
  is_deleted BOOL DEFAULT FALSE,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP(),
  PRIMARY KEY (account_id) NOT ENFORCED
)
CLUSTER BY account_id;

CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.sfdc_opportunities` (
  opportunity_id STRING NOT NULL,  -- 18-char Salesforce Opportunity Id
  account_id STRING NOT NULL,
  opportunity_name STRING,
  stage_name STRING,
  amount_usd FLOAT64,
  close_date DATE,
  is_closed BOOL,
  is_won BOOL,
  is_deleted BOOL DEFAULT FALSE,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP(),
  PRIMARY KEY (opportunity_id) NOT ENFORCED
)
PARTITION BY close_date
CLUSTER BY account_id, stage_name;

-- 9. Lexical Search Index on chunk_text & doc_title (GA)
--    Matches analyzer => 'LOG_ANALYZER' used in mcp/tools.yaml SEARCH() calls.
CREATE SEARCH INDEX IF NOT EXISTS idx_knowledge_chunks_search
ON `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks`(chunk_text, doc_title)
OPTIONS (
  analyzer = 'LOG_ANALYZER'
);

-- 10. Vector Index on embedding (GA)
--     IMPORTANT: BigQuery marks a vector index TEMPORARILY DISABLED until the base table
--     reaches >= 10 MB; VECTOR_SEARCH transparently falls back to exact brute-force search
--     below 10 MB. STORING(...) enables fast pre-filtering on source_type, meeting_id,
--     sfdc_account_id, and is_public_internal (requires NO Row Access Policy on this table).
CREATE VECTOR INDEX IF NOT EXISTS idx_knowledge_chunks_vector
ON `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks`(embedding)
STORING (chunk_id, source_type, meeting_id, sfdc_account_id, is_public_internal, chunk_date)
OPTIONS (
  index_type = 'IVF',
  distance_type = 'COSINE'
);
