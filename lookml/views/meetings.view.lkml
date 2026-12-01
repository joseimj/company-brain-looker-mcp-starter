view: meetings {
  sql_table_name: `@{bq_project}.@{bq_dataset}.meetings` ;;

  dimension: meeting_id {
    primary_key: yes
    type: string
    label: "Meeting ID"
    synonyms: ["call id", "event id", "session id"]
    description: "Canonical unique identifier for a meeting. Matches `meeting_id` returned by the BigQuery Hybrid Search MCP tool."
    sql: ${TABLE}.meeting_id ;;
  }

  dimension: title {
    type: string
    label: "Meeting Title"
    synonyms: ["call title", "meeting name", "subject"]
    description: "Human-readable title of the calendar event or call recording."
    sql: ${TABLE}.title ;;
  }

  # Bound directly to the BigQuery DATE partition column so `always_filter` prunes partitions!
  dimension_group: meeting {
    type: time
    timeframes: [raw, date, week, month, quarter, year]
    datatype: date
    convert_tz: no
    description: "Partition date of the meeting (use for date range filtering and partition pruning)."
    sql: ${TABLE}.meeting_date ;;
  }

  dimension_group: meeting_started {
    type: time
    timeframes: [raw, time]
    datatype: timestamp
    description: "Exact UTC start timestamp of the meeting."
    sql: ${TABLE}.meeting_started_at ;;
  }

  dimension: duration_minutes {
    type: number
    label: "Duration (Minutes)"
    synonyms: ["meeting length", "call duration"]
    description: "Length of the meeting in minutes."
    sql: ${TABLE}.duration_minutes ;;
  }

  dimension: meeting_type {
    type: string
    label: "Meeting Type"
    synonyms: ["call type", "meeting category"]
    description: "Normalized meeting category such as qbr, customer_call, executive_review, or internal_sync."
    sql: ${TABLE}.meeting_type ;;
  }

  dimension: organizer_email {
    type: string
    label: "Organizer Email"
    synonyms: ["host", "meeting owner"]
    description: "Corporate email address of the meeting organizer."
    sql: ${TABLE}.organizer_email ;;
  }

  dimension: summary_text {
    type: string
    label: "Meeting Summary"
    synonyms: ["recap", "executive summary", "notes"]
    description: "Concise structured executive summary of the meeting (for detailed quotes, query the BigQuery Search MCP)."
    sql: ${TABLE}.summary_text ;;
  }

  dimension: source_system {
    type: string
    label: "Source System"
    description: "Originating conferencing or recording system (e.g., google_meet, gong, zoom)."
    sql: ${TABLE}.source_system ;;
  }

  dimension: source_url {
    type: string
    label: "Recording / Meeting URL"
    description: "Direct link to the meeting artifact or recording."
    sql: ${TABLE}.source_url ;;
  }

  dimension: is_confidential {
    type: yesno
    label: "Is Confidential"
    synonyms: ["restricted", "private meeting"]
    description: "Indicates whether the meeting was flagged as restricted or confidential."
    sql: ${TABLE}.is_confidential ;;
  }

  measure: meeting_count {
    type: count
    label: "Meeting Count"
    synonyms: ["number of meetings", "calls", "call volume"]
    description: "Distinct count of authorized meetings matching the active filters."
    drill_fields: [meeting_id, title, meeting_date, meeting_type, organizer_email]
  }

  measure: total_duration_minutes {
    type: sum
    label: "Total Meeting Minutes"
    synonyms: ["total call time"]
    description: "Total duration in minutes across authorized meetings (safe against fan-out via Symmetric Aggregates)."
    sql: ${duration_minutes} ;;
  }

  measure: average_duration_minutes {
    type: average
    label: "Average Meeting Minutes"
    synonyms: ["avg call length"]
    description: "Average meeting length in minutes."
    value_format_name: decimal_1
    sql: ${duration_minutes} ;;
  }

  set: agent_exposed_fields {
    fields: [
      meeting_id,
      title,
      meeting_date,
      meeting_week,
      meeting_month,
      meeting_quarter,
      meeting_year,
      meeting_started_time,
      duration_minutes,
      meeting_type,
      organizer_email,
      summary_text,
      source_system,
      source_url,
      is_confidential,
      meeting_count,
      total_duration_minutes,
      average_duration_minutes
    ]
  }
}
