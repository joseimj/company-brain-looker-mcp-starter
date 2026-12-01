output "cloud_run_service_url" {
  description = "Base HTTPS URL of the deployed BigQuery Hybrid Search MCP Cloud Run service."
  value       = google_cloud_run_v2_service.mcp_search.uri
}

output "mcp_endpoint_url" {
  description = "Streamable HTTP MCP endpoint URL for client configuration."
  value       = "${google_cloud_run_v2_service.mcp_search.uri}/mcp"
}

output "mcp_runtime_service_account" {
  description = "Least-privilege service account email used by the Cloud Run service."
  value       = google_service_account.mcp_runtime.email
}

output "bigquery_dataset_id" {
  description = "Provisioned BigQuery dataset ID."
  value       = google_bigquery_dataset.company_brain.dataset_id
}

output "bigquery_connection_full_id" {
  description = "BigQuery Cloud Resource connection reference (<location>.<connection_id>) for `make bq-init`."
  value       = "${lower(var.bq_location)}.${google_bigquery_connection.vertex_ai.connection_id}"
}

output "bigquery_connection_service_account" {
  description = "Service account created for the BigQuery Cloud Resource connection."
  value       = google_bigquery_connection.vertex_ai.cloud_resource[0].service_account_id
}

output "knowledge_catalog_remote_mcp_url" {
  description = "Google-managed Knowledge Catalog Remote MCP endpoint (active when enable_knowledge_catalog = true)."
  value       = var.enable_knowledge_catalog ? "https://dataplex.googleapis.com/mcp" : "disabled"
}
