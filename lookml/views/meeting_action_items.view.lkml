view: meeting_action_items {
  sql_table_name: `@{bq_project}.@{bq_dataset}.meeting_action_items` ;;

  dimension: action_item_id {
    primary_key: yes
    type: string
    label: "Action Item ID"
    description: "Unique identifier for a follow-up action item captured in a meeting."
    sql: ${TABLE}.action_item_id ;;
  }

  dimension: meeting_id {
    type: string
    hidden: yes
    sql: ${TABLE}.meeting_id ;;
  }

  dimension_group: created {
    type: time
    timeframes: [date, week, month, quarter]
    datatype: date
    convert_tz: no
    description: "Date the action item was created."
    sql: ${TABLE}.created_date ;;
  }

  dimension_group: due {
    type: time
    timeframes: [date, week, month, quarter]
    datatype: date
    convert_tz: no
    description: "Target due date for the action item."
    sql: ${TABLE}.due_date ;;
  }

  dimension: description {
    type: string
    label: "Action Item Description"
    synonyms: ["task", "follow-up", "next step"]
    description: "Text describing the requested follow-up work."
    sql: ${TABLE}.description ;;
  }

  dimension: assignee_email {
    type: string
    label: "Assignee Email"
    synonyms: ["owner", "task owner"]
    description: "Corporate email of the owner assigned to complete the action item."
    sql: ${TABLE}.assignee_email ;;
  }

  dimension: status {
    type: string
    label: "Action Item Status"
    description: "Current state: open, in_progress, completed, or cancelled."
    sql: ${TABLE}.status ;;
  }

  dimension: is_overdue {
    type: yesno
    label: "Is Overdue"
    synonyms: ["past due", "late"]
    description: "True if the action item is still open or in_progress past its due date."
    sql: ${status} IN ('open', 'in_progress') AND ${due_date} < CURRENT_DATE() ;;
  }

  measure: action_item_count {
    type: count
    label: "Total Action Items"
    synonyms: ["all tasks", "follow-up count"]
    description: "Total number of distinct action items across authorized meetings."
  }

  measure: open_action_item_count {
    type: count
    label: "Open Action Items"
    synonyms: ["open tasks", "pending follow-ups", "open next steps"]
    description: "Count of action items currently in open or in_progress status."
    filters: [status: "open, in_progress"]
    drill_fields: [action_item_id, description, assignee_email, due_date, status]
  }

  measure: overdue_action_item_count {
    type: count
    label: "Overdue Action Items"
    description: "Count of open or in-progress action items past their due date."
    filters: [is_overdue: "yes"]
  }

  set: agent_exposed_fields {
    fields: [
      action_item_id,
      created_date,
      due_date,
      description,
      assignee_email,
      status,
      is_overdue,
      action_item_count,
      open_action_item_count,
      overdue_action_item_count
    ]
  }
}
