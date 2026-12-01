resource "google_bigquery_dataset" "company_brain" {
  dataset_id                  = var.bq_dataset_id
  project                     = var.project_id
  location                    = var.bq_location
  friendly_name               = "Company Brain"
  description                 = "Governed meeting intelligence, shared ACL entitlements, Salesforce crosswalk, and hybrid search chunks."
  delete_contents_on_destroy  = false
  default_table_expiration_ms = null
  labels                      = var.labels

  depends_on = [google_project_service.apis]
}

resource "google_bigquery_connection" "vertex_ai" {
  connection_id = var.bq_connection_id
  project       = var.project_id
  location      = var.bq_location
  friendly_name = "Company Brain Vertex AI Connection"
  description   = "Cloud Resource connection for BigQuery ML.GENERATE_EMBEDDING and AI.EMBED."

  cloud_resource {}

  depends_on = [google_project_service.apis]
}

# Allow the BigQuery Cloud Resource connection SA to invoke Vertex AI embedding endpoints.
resource "google_project_iam_member" "bq_conn_aiplatform_user" {
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_bigquery_connection.vertex_ai.cloud_resource[0].service_account_id}"
}

# Optional: Allow semantic reranking (rerank => TRUE) when using AI.SEARCH (Preview).
resource "google_project_iam_member" "bq_conn_discoveryengine_viewer" {
  count = var.enable_ai_search_rerank ? 1 : 0

  project = var.project_id
  role    = "roles/discoveryengine.viewer"
  member  = "serviceAccount:${google_bigquery_connection.vertex_ai.cloud_resource[0].service_account_id}"
}
