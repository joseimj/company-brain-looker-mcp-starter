view: sfdc_accounts {
  sql_table_name: `@{bq_project}.@{bq_dataset}.sfdc_accounts` ;;

  dimension: account_id {
    primary_key: yes
    type: string
    label: "Salesforce Account ID"
    description: "Canonical 18-character case-safe Salesforce Account ID. Prefer filtering on this exact ID when passed from the BigQuery Search MCP."
    sql: ${TABLE}.account_id ;;
  }

  dimension: account_name {
    type: string
    label: "Account Name"
    synonyms: ["customer", "customer name", "client", "company"]
    description: "Official Salesforce customer account name."
    sql: ${TABLE}.account_name ;;
  }

  dimension: industry {
    type: string
    label: "Industry"
    synonyms: ["vertical", "sector"]
    description: "Salesforce account industry classification."
    sql: ${TABLE}.industry ;;
  }

  dimension: account_tier {
    type: string
    label: "Account Tier"
    synonyms: ["segment", "customer tier"]
    description: "Customer segment or tier (e.g., Strategic, Enterprise, Mid-Market, SMB)."
    sql: ${TABLE}.account_tier ;;
  }

  dimension: owner_email {
    type: string
    label: "Account Owner Email"
    synonyms: ["AE", "account executive", "sales rep"]
    description: "Salesforce Account Executive / owner email."
    sql: ${TABLE}.owner_email ;;
  }

  dimension: is_deleted {
    type: yesno
    hidden: yes
    sql: COALESCE(${TABLE}.is_deleted, FALSE) ;;
  }

  dimension: arr_usd {
    type: number
    hidden: yes
    sql: ${TABLE}.arr_usd ;;
  }

  measure: account_count {
    type: count
    label: "Distinct Accounts"
    synonyms: ["number of customers", "customer count"]
    description: "Number of distinct active Salesforce accounts represented in authorized meetings."
  }

  measure: total_arr_usd {
    type: sum
    label: "Total ARR (USD)"
    synonyms: ["ARR", "annual recurring revenue", "contract value"]
    description: "Sum of Annual Recurring Revenue (USD) across distinct active Salesforce accounts (deduplicated via Symmetric Aggregates)."
    value_format_name: usd_0
    sql: ${arr_usd} ;;
  }

  set: agent_exposed_fields {
    fields: [
      account_id,
      account_name,
      industry,
      account_tier,
      owner_email,
      account_count,
      total_arr_usd
    ]
  }
}
