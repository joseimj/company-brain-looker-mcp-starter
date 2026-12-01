-- ============================================================================
-- Deterministic ACL Parity Verification (Search Path == Looker Path)
-- Expected results with seed data:
--   alice@example.com (verified=TRUE)  -> 2 meetings, 3 total chunks (2 mtgs + 1 public doc)
--   bob@example.com   (verified=TRUE)  -> 1 meeting,  2 total chunks (mtg-001 + 1 public doc; mtg-002 hidden!)
--   alice@example.com (verified=FALSE) -> 0 meetings, 0 chunks (unverified email blocked!)
--   '' / NULL         (verified=TRUE)  -> 0 meetings, 0 chunks (fail-closed!)
-- ============================================================================

WITH test_cases AS (
  SELECT 'alice_verified' AS case_name, 'alice@example.com' AS principal_email, TRUE AS email_verified, 2 AS expected_meetings, 3 AS expected_chunks
  UNION ALL
  SELECT 'bob_verified', 'bob@example.com', TRUE, 1, 2
  UNION ALL
  SELECT 'alice_unverified', 'alice@example.com', FALSE, 0, 0
  UNION ALL
  SELECT 'empty_email', '', TRUE, 0, 0
  UNION ALL
  SELECT 'null_email', NULL, TRUE, 0, 0
),
effective_principals AS (
  SELECT
    case_name,
    expected_meetings,
    expected_chunks,
    CASE
      WHEN email_verified IS TRUE THEN LOWER(NULLIF(TRIM(principal_email), ''))
      ELSE NULL
    END AS principal_id
  FROM test_cases
),
looker_path AS (
  SELECT
    ep.case_name,
    COUNT(DISTINCT m.meeting_id) AS visible_meetings_looker
  FROM effective_principals ep
  LEFT JOIN `__PROJECT_ID__.__DATASET_ID__.meetings` m
    ON ep.principal_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM `__PROJECT_ID__.__DATASET_ID__.meeting_acl_principals` acl
      WHERE acl.meeting_id = m.meeting_id
        AND acl.principal_id = ep.principal_id
    )
  GROUP BY ep.case_name
),
search_path AS (
  SELECT
    ep.case_name,
    COUNT(DISTINCT IF(c.meeting_id IS NOT NULL, c.meeting_id, NULL)) AS visible_meetings_search,
    COUNT(DISTINCT c.chunk_id) AS visible_total_chunks_search
  FROM effective_principals ep
  LEFT JOIN `__PROJECT_ID__.__DATASET_ID__.knowledge_chunks` c
    ON ep.principal_id IS NOT NULL
    AND (
      c.is_public_internal = TRUE
      OR (
        c.meeting_id IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM `__PROJECT_ID__.__DATASET_ID__.meeting_acl_principals` acl
          WHERE acl.meeting_id = c.meeting_id
            AND acl.principal_id = ep.principal_id
        )
      )
    )
  GROUP BY ep.case_name
)
SELECT
  ep.case_name,
  COALESCE(ep.principal_id, '<BLOCKED/NULL>') AS effective_principal,
  ep.expected_meetings,
  lp.visible_meetings_looker,
  sp.visible_meetings_search,
  ep.expected_chunks,
  sp.visible_total_chunks_search,
  (
    lp.visible_meetings_looker = ep.expected_meetings
    AND sp.visible_meetings_search = ep.expected_meetings
    AND lp.visible_meetings_looker = sp.visible_meetings_search
    AND sp.visible_total_chunks_search = ep.expected_chunks
  ) AS acl_parity_passed
FROM effective_principals ep
JOIN looker_path lp USING (case_name)
JOIN search_path sp USING (case_name)
ORDER BY ep.case_name;
