connection: "@{looker_connection}"

include: "/views/*.view.lkml"

datagroup: company_brain_default_datagroup {
  sql_trigger: SELECT MAX(updated_at) FROM `@{bq_project}.@{bq_dataset}.meetings` ;;
  max_cache_age: "1 hour"
}

persist_with: company_brain_default_datagroup

# ==============================================================================
# Governed Explore: Structured Meeting Intelligence + Salesforce CRM Metrics
#
# Security guarantees:
#   1. Fail-closed row-level visibility via sql_always_where against the exact
#      same BigQuery `meeting_acl_principals` table used by the Search MCP.
#   2. Requires Looker's `email` user attribute to be IdP-managed with
#      `user_can_edit: false` (default for Looker's built-in `email` attribute).
#   3. Explicit `fields:` allowlist exposes only agent-approved view sets.
#   4. Unstructured `knowledge_chunks` is intentionally excluded to prevent
#      fan-out and token bloat; use the BigQuery Hybrid Search MCP for text
#      retrieval and pass returned `meeting_id` / `sfdc_account_id` keys here.
# ==============================================================================
explore: meetings_crm_intelligence {
  from: meetings
  view_name: meetings
  label: "Meetings & Salesforce Intelligence"
  description: "Governed meeting metadata, decisions, and action items joined cleanly to active Salesforce Accounts and Opportunities via canonical 18-character sfdc_account_id keys. Enforces per-user meeting visibility automatically."

  sql_always_where:
    EXISTS (
      SELECT 1
      FROM `@{bq_project}.@{bq_dataset}.meeting_acl_principals` AS acl
      WHERE acl.meeting_id = ${meetings.meeting_id}
        AND acl.principal_id = LOWER(NULLIF(TRIM('{{ _user_attributes["email"] | replace: "'", "" }}'), ''))
    ) ;;

  # Default 90-day partition filter prevents unbounded scans on partitioned tables.
  # Agents and users can widen or override this filter explicitly.
  always_filter: {
    filters: [meetings.meeting_date: "90 days"]
  }

  # Explicit field allowlist guarantees internal/helper fields cannot surface in MCP.
  fields: [
    meetings.agent_exposed_fields*,
    meeting_decisions.agent_exposed_fields*,
    meeting_action_items.agent_exposed_fields*,
    meeting_account_map.agent_exposed_fields*,
    sfdc_accounts.agent_exposed_fields*,
    sfdc_opportunities.agent_exposed_fields*
  ]

  join: meeting_decisions {
    type: left_outer
    relationship: one_to_many
    sql_on: ${meetings.meeting_id} = ${meeting_decisions.meeting_id} ;;
  }

  join: meeting_action_items {
    type: left_outer
    relationship: one_to_many
    sql_on: ${meetings.meeting_id} = ${meeting_action_items.meeting_id} ;;
  }

  join: meeting_account_map {
    type: left_outer
    relationship: one_to_many
    sql_on: ${meetings.meeting_id} = ${meeting_account_map.meeting_id} ;;
  }

  join: sfdc_accounts {
    type: left_outer
    relationship: many_to_one
    sql_on: ${meeting_account_map.sfdc_account_id} = ${sfdc_accounts.account_id}
      AND NOT COALESCE(sfdc_accounts.is_deleted, FALSE) ;;
  }

  join: sfdc_opportunities {
    type: left_outer
    relationship: one_to_many
    sql_on: ${sfdc_accounts.account_id} = ${sfdc_opportunities.account_id}
      AND NOT COALESCE(sfdc_opportunities.is_deleted, FALSE) ;;
  }

  # Optional: Pre-built LookML Quick Start for Looker UI / Conversational Analytics
  query: open_action_items_by_account {
    description: "Open meeting action items alongside active Salesforce ARR and open pipeline by account."
    dimensions: [sfdc_accounts.account_name, sfdc_accounts.account_tier]
    measures: [
      meetings.meeting_count,
      meeting_action_items.open_action_item_count,
      sfdc_accounts.total_arr_usd,
      sfdc_opportunities.open_pipeline_usd
    ]
    filters: [meetings.meeting_date: "90 days"]
    sorts: [sfdc_opportunities.open_pipeline_usd: desc]
    limit: 25
  }
}

# LookML Data Tests (run in Looker IDE / CI before deploying to production)
test: meetings_primary_key_is_unique {
  explore_source: meetings_crm_intelligence {
    column: meeting_id {}
    column: meeting_count {}
    filters: {
      field: meetings.meeting_date
      value: "365 days"
    }
  }
  assert: meeting_count_is_one_per_id {
    expression: ${meetings.meeting_count} = 1 ;;
  }
}

test: sfdc_accounts_arr_is_non_negative {
  explore_source: meetings_crm_intelligence {
    column: account_id {
      field: sfdc_accounts.account_id
    }
    column: total_arr_usd {
      field: sfdc_accounts.total_arr_usd
    }
    filters: {
      field: meetings.meeting_date
      value: "365 days"
    }
    filters: {
      field: sfdc_accounts.account_id
      value: "-NULL"
    }
  }
  assert: arr_non_negative {
    expression: ${sfdc_accounts.total_arr_usd} >= 0 ;;
  }
}
