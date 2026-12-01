view: meeting_decisions {
  sql_table_name: `@{bq_project}.@{bq_dataset}.meeting_decisions` ;;

  dimension: decision_id {
    primary_key: yes
    type: string
    label: "Decision ID"
    description: "Unique identifier for a structured decision captured in a meeting."
    sql: ${TABLE}.decision_id ;;
  }

  dimension: meeting_id {
    type: string
    hidden: yes
    sql: ${TABLE}.meeting_id ;;
  }

  dimension_group: decision {
    type: time
    timeframes: [date, week, month, quarter, year]
    datatype: date
    convert_tz: no
    description: "Date the decision was recorded."
    sql: ${TABLE}.decision_date ;;
  }

  dimension: decision_summary {
    type: string
    label: "Decision Summary"
    synonyms: ["agreement", "resolution", "outcome"]
    description: "Concise statement of the decision made during the meeting."
    sql: ${TABLE}.decision_summary ;;
  }

  dimension: owner_email {
    type: string
    label: "Decision Owner Email"
    description: "Email address of the person accountable for the decision."
    sql: ${TABLE}.owner_email ;;
  }

  dimension: status {
    type: string
    label: "Decision Status"
    description: "Lifecycle status of the decision: agreed, revisited, or superseded."
    sql: ${TABLE}.status ;;
  }

  measure: decision_count {
    type: count
    label: "Decision Count"
    description: "Number of distinct decisions captured across authorized meetings."
    drill_fields: [decision_id, decision_date, decision_summary, owner_email, status]
  }

  set: agent_exposed_fields {
    fields: [
      decision_id,
      decision_date,
      decision_month,
      decision_quarter,
      decision_summary,
      owner_email,
      status,
      decision_count
    ]
  }
}
