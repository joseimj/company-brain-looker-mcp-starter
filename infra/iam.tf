# Dedicated least-privilege runtime identity for the Cloud Run MCP Search service.
resource "google_service_account" "mcp_runtime" {
  account_id   = "company-brain-mcp-sa"
  project      = var.project_id
  display_name = "Company Brain Hybrid Search MCP Runtime SA"
  description  = "Least-privilege service account executing read-only BigQuery hybrid search queries for MCP Toolbox."

  depends_on = [google_project_service.apis]
}

# Required to run BigQuery query jobs (cost-bounded by maximumBytesBilled in tools.yaml).
resource "google_project_iam_member" "mcp_bq_job_user" {
  project = var.project_id
  role    = "roles/bigquery.jobUser"
  member  = "serviceAccount:${google_service_account.mcp_runtime.email}"
}

# Dataset-scoped read-only access (NOT project-wide) strictly to the Company Brain dataset.
resource "google_bigquery_dataset_iam_member" "mcp_bq_data_viewer" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.company_brain.dataset_id
  role       = "roles/bigquery.dataViewer"
  member     = "serviceAccount:${google_service_account.mcp_runtime.email}"
}

# Required to evaluate ML.GENERATE_EMBEDDING / AI.EMBED remote models via the BQ connection.
resource "google_bigquery_connection_iam_member" "mcp_bq_connection_user" {
  project       = var.project_id
  location      = var.bq_location
  connection_id = google_bigquery_connection.vertex_ai.connection_id
  role          = "roles/bigquery.connectionUser"
  member        = "serviceAccount:${google_service_account.mcp_runtime.email}"
}

# Optional: Required on the caller/runtime SA when AI.SEARCH uses rerank => TRUE.
resource "google_project_iam_member" "mcp_discoveryengine_viewer" {
  count = var.enable_ai_search_rerank ? 1 : 0

  project = var.project_id
  role    = "roles/discoveryengine.viewer"
  member  = "serviceAccount:${google_service_account.mcp_runtime.email}"
}

# Secret Manager access scoped strictly to the tools.yaml secret.
resource "google_secret_manager_secret_iam_member" "mcp_tools_secret_accessor" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.tools_yaml.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.mcp_runtime.email}"
}

# Explicit Cloud Run invoker bindings (zero unauthenticated bindings by default).
# When clients pass BOTH Cloud Run IAM auth AND an Identity Platform JWT, send the
# Cloud Run identity token in `X-Serverless-Authorization` and the Identity Platform JWT
# in `Authorization: Bearer <id_token>`.
resource "google_cloud_run_v2_service_iam_member" "invokers" {
  for_each = toset(var.invoker_members)

  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.mcp_search.name
  role     = "roles/run.invoker"
  member   = each.value
}
