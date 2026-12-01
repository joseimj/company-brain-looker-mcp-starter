-- ============================================================================
-- Synthetic Seed Data for End-to-End ACL & Entity-Linking Verification
--
-- Two test users:
--   alice@example.com : Authorized for mtg-001 (Acme QBR) AND mtg-002 (Confidential M&A)
--   bob@example.com   : Authorized ONLY for mtg-001 (Acme QBR) + company-wide GitHub docs
-- ============================================================================

-- Salesforce Accounts
MERGE `__PROJECT_ID__.__DATASET_ID__.sfdc_accounts` T
USING (
  SELECT '001000000000001AAA' AS account_id, 'Acme Corp' AS account_name, 'Manufacturing' AS industry, 'Enterprise' AS account_tier, 450000.0 AS arr_usd, 'alice@example.com' AS owner_email, FALSE AS is_deleted
  UNION ALL
  SELECT '001000000000002AAA', 'Globex Systems', 'FinTech', 'Strategic', 1200000.0, 'alice@example.com', FALSE
  UNION ALL
  SELECT '001000000000003AAA', 'Deleted Legacy Co', 'Retail', 'SMB', 15000.0, 'bob@example.com', TRUE
) S
ON T.account_id = S.account_id
WHEN NOT MATCHED THEN
  INSERT (account_id, account_name, industry, account_tier, arr_usd, owner_email, is_deleted)
  VALUES (S.account_id, S.account_name, S.industry, S.account_tier, S.arr_usd, S.owner_email, S.is_deleted);

-- Salesforce Opportunities
MERGE `__PROJECT_ID__.__DATASET_ID__.sfdc_opportunities` T
USING (
  SELECT '006000000000001AAA' AS opportunity_id, '001000000000001AAA' AS account_id, 'Acme 2026 Expansion' AS opportunity_name, 'Negotiation' AS stage_name, 180000.0 AS amount_usd, DATE '2026-12-20' AS close_date, FALSE AS is_closed, FALSE AS is_won, FALSE AS is_deleted
  UNION ALL
  SELECT '006000000000002AAA', '001000000000002AAA', 'Globex Platform Renewal', 'Commit', 600000.0, DATE '2026-12-31', FALSE, FALSE, FALSE
) S
ON T.opportunity_id = S.opportunity_id
WHEN NOT MATCHED THEN
  INSERT (opportunity_id, account_id, opportunity_name, stage_name, amount_usd, close_date, is_closed, is_won, is_deleted)
  VALUES (S.opportunity_id, S.account_id, S.opportunity_name, S.stage_name, S.amount_usd, S.close_date, S.is_closed, S.is_won, S.is_deleted);

-- Meetings
MERGE `__PROJECT_ID__.__DATASET_ID__.meetings` T
USING (
  SELECT 'mtg-001' AS meeting_id, 'Acme Q4 Executive QBR' AS title, TIMESTAMP '2026-11-15 17:00:00 UTC' AS meeting_started_at, DATE '2026-11-15' AS meeting_date, 45 AS duration_minutes, 'qbr' AS meeting_type, 'alice@example.com' AS organizer_email, 'Reviewed BigQuery migration blockers and SSO timeline for Q4 renewal.' AS summary_text, 'google_meet' AS source_system, 'https://meet.example.com/mtg-001' AS source_url, FALSE AS is_confidential
  UNION ALL
  SELECT 'mtg-002', 'Globex Confidential Pricing & M&A Review', TIMESTAMP '2026-11-18 19:00:00 UTC', DATE '2026-11-18', 60, 'executive_review', 'alice@example.com', 'Confidential discussion on custom discount floor and acquisition timeline.', 'google_meet', 'https://meet.example.com/mtg-002', TRUE
) S
ON T.meeting_id = S.meeting_id
WHEN NOT MATCHED THEN
  INSERT (meeting_id, title, meeting_started_at, meeting_date, duration_minutes, meeting_type, organizer_email, summary_text, source_system, source_url, is_confidential)
  VALUES (S.meeting_id, S.title, S.meeting_started_at, S.meeting_date, S.duration_minutes, S.meeting_type, S.organizer_email, S.summary_text, S.source_system, S.source_url, S.is_confidential);

-- Decisions & Action Items
MERGE `__PROJECT_ID__.__DATASET_ID__.meeting_decisions` T
USING (
  SELECT 'dec-001' AS decision_id, 'mtg-001' AS meeting_id, DATE '2026-11-15' AS decision_date, 'Prioritize OIDC federation before enabling external MCP clients.' AS decision_summary, 'alice@example.com' AS owner_email, 'agreed' AS status
  UNION ALL
  SELECT 'dec-002', 'mtg-002', DATE '2026-11-18', 'Approve 18% strategic discount ceiling pending legal sign-off.', 'alice@example.com', 'agreed'
) S
ON T.decision_id = S.decision_id
WHEN NOT MATCHED THEN
  INSERT (decision_id, meeting_id, decision_date, decision_summary, owner_email, status)
  VALUES (S.decision_id, S.meeting_id, S.decision_date, S.decision_summary, S.owner_email, S.status);

MERGE `__PROJECT_ID__.__DATASET_ID__.meeting_action_items` T
USING (
  SELECT 'ai-001' AS action_item_id, 'mtg-001' AS meeting_id, DATE '2026-11-15' AS created_date, DATE '2026-12-05' AS due_date, 'Share Looker MCP OAuth redirect URI list with Acme security.' AS description, 'bob@example.com' AS assignee_email, 'open' AS status
  UNION ALL
  SELECT 'ai-002', 'mtg-002', DATE '2026-11-18', DATE '2026-12-01', 'Draft confidential Globex order form addendum.', 'alice@example.com', 'open'
) S
ON T.action_item_id = S.action_item_id
WHEN NOT MATCHED THEN
  INSERT (action_item_id, meeting_id, created_date, due_date, description, assignee_email, status)
  VALUES (S.action_item_id, S.meeting_id, S.created_date, S.due_date, S.description, S.assignee_email, S.status);

-- Canonical Meeting <-> Salesforce Account Crosswalk
MERGE `__PROJECT_ID__.__DATASET_ID__.meeting_account_map` T
USING (
  SELECT 'mtg-001' AS meeting_id, '001000000000001AAA' AS sfdc_account_id, 'crm_event_what_id' AS match_method, 1.0 AS confidence_score, TRUE AS is_primary_account
  UNION ALL
  SELECT 'mtg-002', '001000000000002AAA', 'crm_event_what_id', 1.0, TRUE
) S
ON T.meeting_id = S.meeting_id AND T.sfdc_account_id = S.sfdc_account_id
WHEN NOT MATCHED THEN
  INSERT (meeting_id, sfdc_account_id, match_method, confidence_score, is_primary_account)
  VALUES (S.meeting_id, S.sfdc_account_id, S.match_method, S.confidence_score, S.is_primary_account);

-- Shared Single-Source-of-Truth Entitlements
-- Alice sees mtg-001 and mtg-002; Bob sees ONLY mtg-001.
MERGE `__PROJECT_ID__.__DATASET_ID__.meeting_acl_principals` T
USING (
  SELECT 'mtg-001' AS meeting_id, 'alice@example.com' AS principal_id, 'organizer' AS grant_source
  UNION ALL
  SELECT 'mtg-001', 'bob@example.com', 'attendee'
  UNION ALL
  SELECT 'mtg-002', 'alice@example.com', 'organizer'
) S
ON T.meeting_id = S.meeting_id AND T.principal_id = S.principal_id
WHEN NOT MATCHED THEN
  INSERT (meeting_id, principal_id, grant_source)
  VALUES (S.meeting_id, S.principal_id, S.grant_source);

-- Seed Knowledge Chunks with real embeddings via ML.GENERATE_EMBEDDING.
-- Note: ML.GENERATE_EMBEDDING automatically passes through all source columns.
MERGE `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks` T
USING (
  SELECT
    chunk_id,
    source_type,
    meeting_id,
    sfdc_account_id,
    doc_uri,
    doc_title,
    speaker_name,
    chunk_index,
    chunk_date,
    content AS chunk_text,
    is_public_internal,
    ml_generate_embedding_result AS embedding
  FROM ML.GENERATE_EMBEDDING(
    MODEL `__PROJECT_ID__.__DATASET_ID__.text_embedding_model`,
    (
      SELECT 'chk-001' AS chunk_id, 'meeting_transcript' AS source_type, 'mtg-001' AS meeting_id, '001000000000001AAA' AS sfdc_account_id, 'https://meet.example.com/mtg-001' AS doc_uri, 'Acme Q4 Executive QBR' AS doc_title, 'Alice' AS speaker_name, 1 AS chunk_index, DATE '2026-11-15' AS chunk_date, 'Acme CTO asked about OIDC single sign-on, row-level security alignment between BigQuery and Looker, and Q4 expansion pricing.' AS content, FALSE AS is_public_internal
      UNION ALL
      SELECT 'chk-002', 'meeting_transcript', 'mtg-002', '001000000000002AAA', 'https://meet.example.com/mtg-002', 'Globex Confidential Pricing & M&A Review', 'Alice', 1, DATE '2026-11-18', 'Confidential: Globex CFO requested an 18 percent discount floor tied to their planned Q1 acquisition announcement.', FALSE
      UNION ALL
      SELECT 'chk-003', 'github_doc', NULL, NULL, 'https://github.com/example-org/docs/blob/main/security/mcp-auth.md', 'MCP Auth Architecture Guide', NULL, 1, DATE '2026-11-10', 'All internal MCP servers must enforce per-user OIDC or OAuth 2.1 tokens and fail closed when principal claims are absent.', TRUE
    ),
    STRUCT('RETRIEVAL_DOCUMENT' AS task_type)
  )
  WHERE LENGTH(COALESCE(ml_generate_embedding_status, '')) = 0
) S
ON T.chunk_id = S.chunk_id
WHEN NOT MATCHED THEN
  INSERT (chunk_id, source_type, meeting_id, sfdc_account_id, doc_uri, doc_title, speaker_name, chunk_index, chunk_date, chunk_text, is_public_internal, embedding)
  VALUES (S.chunk_id, S.source_type, S.meeting_id, S.sfdc_account_id, S.doc_uri, S.doc_title, S.speaker_name, S.chunk_index, S.chunk_date, S.chunk_text, S.is_public_internal, S.embedding);
