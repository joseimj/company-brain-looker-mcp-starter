view: meeting_account_map {
  sql_table_name: `@{bq_project}.@{bq_dataset}.meeting_account_map` ;;

  dimension: pk {
    primary_key: yes
    hidden: yes
    type: string
    sql: CONCAT(${TABLE}.meeting_id, '|', ${TABLE}.sfdc_account_id) ;;
  }

  dimension: meeting_id {
    type: string
    hidden: yes
    sql: ${TABLE}.meeting_id ;;
  }

  dimension: sfdc_account_id {
    type: string
    label: "Mapped SFDC Account ID"
    description: "Canonical 18-character Salesforce Account ID linked to the meeting via upstream entity resolution."
    sql: ${TABLE}.sfdc_account_id ;;
  }

  dimension: match_method {
    type: string
    label: "Account Match Method"
    description: "How the meeting was linked to the Salesforce Account (e.g., crm_event_what_id, calendar_domain, manual)."
    sql: ${TABLE}.match_method ;;
  }

  dimension: confidence_score {
    type: number
    label: "Entity Match Confidence"
    description: "Confidence score from 0.0 to 1.0 assigned by the upstream entity-resolution pipeline."
    value_format_name: decimal_2
    sql: ${TABLE}.confidence_score ;;
  }

  dimension: is_primary_account {
    type: yesno
    label: "Is Primary Account"
    description: "True when this Salesforce Account is the primary customer discussed in the meeting."
    sql: ${TABLE}.is_primary_account ;;
  }

  set: agent_exposed_fields {
    fields: [
      sfdc_account_id,
      match_method,
      confidence_score,
      is_primary_account
    ]
  }
}
