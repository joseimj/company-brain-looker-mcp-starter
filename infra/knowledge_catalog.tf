# Optional Knowledge Catalog (Dataplex Universal Catalog) IAM bindings.
# Enabling dataplex.googleapis.com in main.tf automatically enables the
# Knowledge Catalog Remote MCP server at https://dataplex.googleapis.com/mcp (GA).

resource "google_project_iam_member" "knowledge_catalog_mcp_users" {
  for_each = var.enable_knowledge_catalog ? toset(var.knowledge_catalog_agent_members) : toset([])

  project = var.project_id
  role    = "roles/mcp.toolUser"
  member  = each.value

  depends_on = [google_project_service.apis]
}

resource "google_project_iam_member" "knowledge_catalog_viewers" {
  for_each = var.enable_knowledge_catalog ? toset(var.knowledge_catalog_agent_members) : toset([])

  project = var.project_id
  role    = "roles/dataplex.catalogViewer"
  member  = each.value

  depends_on = [google_project_service.apis]
}

# Optional: Required when syncing Looker (Google Cloud core) metadata into Knowledge Catalog.
resource "google_project_iam_member" "looker_catalog_metadata_editor" {
  count = (var.enable_knowledge_catalog && var.looker_core_service_agent != "") ? 1 : 0

  project = var.project_id
  role    = "roles/dataplex.catalogEditor"
  member  = "serviceAccount:${var.looker_core_service_agent}"

  depends_on = [google_project_service.apis]
}
