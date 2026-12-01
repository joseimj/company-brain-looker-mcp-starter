view: sfdc_opportunities {
  sql_table_name: `@{bq_project}.@{bq_dataset}.sfdc_opportunities` ;;

  dimension: opportunity_id {
    primary_key: yes
    type: string
    label: "Opportunity ID"
    synonyms: ["deal id", "opp id"]
    description: "Canonical 18-character Salesforce Opportunity ID."
    sql: ${TABLE}.opportunity_id ;;
  }

  dimension: account_id {
    type: string
    hidden: yes
    sql: ${TABLE}.account_id ;;
  }

  dimension: opportunity_name {
    type: string
    label: "Opportunity Name"
    synonyms: ["deal name", "opp name"]
    description: "Name of the Salesforce sales opportunity."
    sql: ${TABLE}.opportunity_name ;;
  }

  dimension: stage_name {
    type: string
    label: "Opportunity Stage"
    synonyms: ["deal stage", "sales stage", "funnel stage"]
    description: "Current Salesforce sales stage (e.g., Discovery, Negotiation, Commit, Closed Won)."
    sql: ${TABLE}.stage_name ;;
  }

  dimension_group: close {
    type: time
    timeframes: [date, week, month, quarter, year]
    datatype: date
    convert_tz: no
    description: "Expected or actual close date of the Salesforce opportunity."
    sql: ${TABLE}.close_date ;;
  }

  dimension: is_closed {
    type: yesno
    label: "Is Closed"
    description: "True if the Salesforce opportunity is closed (won or lost)."
    sql: COALESCE(${TABLE}.is_closed, FALSE) ;;
  }

  dimension: is_won {
    type: yesno
    label: "Is Won"
    description: "True if the Salesforce opportunity is Closed Won."
    sql: COALESCE(${TABLE}.is_won, FALSE) ;;
  }

  dimension: is_deleted {
    type: yesno
    hidden: yes
    sql: COALESCE(${TABLE}.is_deleted, FALSE) ;;
  }

  dimension: opportunity_amount_usd {
    type: number
    label: "Opportunity Amount (USD)"
    synonyms: ["deal size", "opp amount"]
    description: "Individual opportunity value in USD (use measures for rollups)."
    value_format_name: usd_0
    sql: ${TABLE}.amount_usd ;;
  }

  measure: opportunity_count {
    type: count
    label: "Opportunity Count"
    synonyms: ["deal count", "number of opportunities"]
    description: "Distinct count of active Salesforce opportunities linked to authorized meeting accounts."
  }

  measure: open_pipeline_usd {
    type: sum
    label: "Open Pipeline (USD)"
    synonyms: ["active pipeline", "open deals", "pipeline value"]
    description: "Total USD value of open (not closed) Salesforce opportunities for authorized accounts."
    value_format_name: usd_0
    filters: [is_closed: "no"]
    sql: ${opportunity_amount_usd} ;;
    drill_fields: [opportunity_id, opportunity_name, stage_name, close_date, opportunity_amount_usd]
  }

  measure: closed_won_usd {
    type: sum
    label: "Closed Won Amount (USD)"
    synonyms: ["bookings", "won revenue", "closed deals"]
    description: "Total USD value of Closed Won Salesforce opportunities for authorized accounts."
    value_format_name: usd_0
    filters: [is_won: "yes"]
    sql: ${opportunity_amount_usd} ;;
  }

  set: agent_exposed_fields {
    fields: [
      opportunity_id,
      opportunity_name,
      stage_name,
      close_date,
      close_month,
      close_quarter,
      close_year,
      is_closed,
      is_won,
      opportunity_amount_usd,
      opportunity_count,
      open_pipeline_usd,
      closed_won_usd
    ]
  }
}
