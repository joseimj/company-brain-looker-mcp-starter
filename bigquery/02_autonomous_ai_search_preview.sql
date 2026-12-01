-- ============================================================================
-- OPTIONAL EVOLUTION: Autonomous Embedding Generation (GA) + AI.SEARCH Hybrid (Preview)
--
-- Eliminates batch embedding pipelines by maintaining embeddings asynchronously
-- inside BigQuery and running hybrid semantic + lexical search + reranking in one call.
--
-- Requirements:
--   - BigQuery Connection User (roles/bigquery.connectionUser) on __BQ_CONNECTION_ID__
--   - Vertex AI User (roles/aiplatform.user) on the connection's service account
--   - For rerank => TRUE: Discovery Engine API enabled + roles/discoveryengine.viewer
--     on the executing identity (Cloud Run MCP runtime SA)
-- ============================================================================

CREATE TABLE IF NOT EXISTS `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks_auto` (
  chunk_id STRING NOT NULL,
  source_type STRING NOT NULL,
  meeting_id STRING,
  sfdc_account_id STRING,
  doc_uri STRING,
  doc_title STRING,
  speaker_name STRING,
  chunk_index INT64,
  chunk_date DATE NOT NULL,
  chunk_text STRING NOT NULL,
  is_public_internal BOOL DEFAULT FALSE,
  chunk_embedding STRUCT<result ARRAY<FLOAT64>, status STRING>
    GENERATED ALWAYS AS (
      AI.EMBED(
        chunk_text,
        connection_id => '__PROJECT_ID__.__BQ_CONNECTION_ID__',
        endpoint => '__EMBEDDING_MODEL__'
        -- Built-in zero-egress alternative (runs on BigQuery slots, no connection_id/endpoint):
        -- AI.EMBED(chunk_text, model => 'embeddinggemma-300m')
      )
    ) STORED OPTIONS (asynchronous = TRUE),
  PRIMARY KEY (chunk_id) NOT ENFORCED
)
PARTITION BY chunk_date
CLUSTER BY source_type, meeting_id;

-- Hybrid Vector Index with lexical_search_columns accelerates AI.SEARCH(mode => 'HYBRID').
-- Any column listed in lexical_search_columns MUST also appear in STORING(...).
CREATE VECTOR INDEX IF NOT EXISTS idx_knowledge_chunks_auto_hybrid
ON `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks_auto`(chunk_embedding)
STORING (chunk_id, source_type, meeting_id, sfdc_account_id, is_public_internal, chunk_text)
OPTIONS (
  index_type = 'IVF',
  distance_type = 'COSINE',
  lexical_search_columns = ['chunk_text']
);

-- Example query using AI.SEARCH with HYBRID mode (Preview) and semantic reranking.
-- Note: base_table_query only allows SELECT/FROM/WHERE without logical views or subqueries;
-- therefore ACL enforcement is applied over an over-fetched candidate pool (top_k => 100)
-- before trimming to the final limit.
--
-- SELECT
--   s.base.chunk_id,
--   s.base.source_type,
--   s.base.meeting_id,
--   s.base.sfdc_account_id,
--   s.base.doc_title,
--   s.base.doc_uri,
--   s.base.chunk_text,
--   ROUND(s.rerank_score, 6) AS rerank_score,
--   ROUND(s.distance, 6) AS distance
-- FROM AI.SEARCH(
--   TABLE `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks_auto`,
--   'chunk_text',
--   @search_query,
--   mode => 'HYBRID',
--   top_k => 100,
--   distance_type => 'COSINE',
--   rerank => TRUE
-- ) AS s
-- WHERE (
--   s.base.is_public_internal = TRUE
--   OR EXISTS (
--     SELECT 1
--     FROM `__PROJECT_ID__.__DATASET_ID__.meeting_acl_principals` AS acl
--     WHERE acl.meeting_id = s.base.meeting_id
--       AND acl.principal_id = LOWER(NULLIF(TRIM(@caller_email), ''))
--   )
-- )
-- ORDER BY s.rerank_score DESC, s.distance ASC
-- LIMIT 10;
