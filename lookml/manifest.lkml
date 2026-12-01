project_name: "company_brain"

# Configure these constants once for your environment.
constant: looker_connection {
  value: "company_brain_bigquery"
  export: override_optional
}

constant: bq_project {
  value: "my-company-brain-prod"
  export: override_optional
}

constant: bq_dataset {
  value: "company_brain"
  export: override_optional
}
