locals {
  required_apis = toset(concat(
    [
      "aiplatform.googleapis.com",
      "bigquery.googleapis.com",
      "bigqueryconnection.googleapis.com",
      "iam.googleapis.com",
      "run.googleapis.com",
      "secretmanager.googleapis.com",
    ],
    var.enable_ai_search_rerank ? ["discoveryengine.googleapis.com"] : [],
    var.enable_knowledge_catalog ? ["dataplex.googleapis.com", "datalineage.googleapis.com"] : []
  ))

  effective_allowed_origins = var.allowed_origins != "" ? var.allowed_origins : trimsuffix(var.toolbox_public_url, "/")
  effective_allowed_hosts   = var.allowed_hosts != "" ? var.allowed_hosts : split("/", replace(replace(var.toolbox_public_url, "https://", ""), "http://", ""))[0]
}

resource "google_project_service" "apis" {
  for_each = local.required_apis

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
