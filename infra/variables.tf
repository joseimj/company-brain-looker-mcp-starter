variable "project_id" {
  description = "Google Cloud project ID hosting BigQuery, Cloud Run, and Secret Manager."
  type        = string
}

variable "region" {
  description = "Google Cloud region for Cloud Run and regional resources (e.g., us-central1)."
  type        = string
  default     = "us-central1"
}

variable "bq_location" {
  description = "BigQuery dataset and Cloud Resource connection location (e.g., US, EU, or us-central1)."
  type        = string
  default     = "US"
}

variable "bq_dataset_id" {
  description = "BigQuery dataset ID for Company Brain structured, entitlement, and chunk tables."
  type        = string
  default     = "company_brain"
}

variable "bq_connection_id" {
  description = "BigQuery Cloud Resource connection ID used to call Vertex AI embedding models."
  type        = string
  default     = "vertex_ai_conn"
}

variable "identity_platform_project_id" {
  description = "GCP / Firebase project ID issuing Google Identity Platform OIDC JWTs (https://securetoken.google.com/<id>)."
  type        = string
}

variable "service_name" {
  description = "Cloud Run service name for the BigQuery Hybrid Search MCP server."
  type        = string
  default     = "company-brain-search-mcp"
}

variable "toolbox_image" {
  description = "Container image for MCP Toolbox for Databases (pin a specific tag or digest in production)."
  type        = string
  default     = "us-central1-docker.pkg.dev/database-toolbox/toolbox/toolbox:1.17.0"
}

variable "tools_config_path" {
  description = "Relative path from infra/ to the MCP Toolbox YAML file uploaded to Secret Manager."
  type        = string
  default     = "../mcp/tools.yaml"
}

variable "toolbox_public_url" {
  description = "Absolute HTTPS URL advertised in OAuth Protected Resource Metadata (TOOLBOX_URL). Required when mcpEnabled: true. Set to your load balancer custom domain (e.g., https://mcp-search.internal.example.com) or your Cloud Run URL after first apply."
  type        = string
}

variable "allowed_hosts" {
  description = "Comma-separated hostnames passed to --allowed-hosts to protect against DNS rebinding attacks (e.g., mcp-search.internal.example.com)."
  type        = string
  default     = ""
}

variable "allowed_origins" {
  description = "Comma-separated origins passed to --allowed-origins for CORS validation. Leave empty to restrict to toolbox_public_url."
  type        = string
  default     = ""
}

variable "cloud_run_ingress" {
  description = "Cloud Run ingress setting. Defaults to INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER for defense-in-depth (use INGRESS_TRAFFIC_ALL only with Cloud Run IAM invoker or a WAF/LB in front)."
  type        = string
  default     = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  validation {
    condition = contains([
      "INGRESS_TRAFFIC_ALL",
      "INGRESS_TRAFFIC_INTERNAL_ONLY",
      "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER",
    ], var.cloud_run_ingress)
    error_message = "cloud_run_ingress must be one of INGRESS_TRAFFIC_ALL, INGRESS_TRAFFIC_INTERNAL_ONLY, or INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER."
  }
}

variable "invoker_members" {
  description = "IAM members granted roles/run.invoker on the Cloud Run service (e.g., ['serviceAccount:agent-gateway@my-proj.iam.gserviceaccount.com', 'group:ai-users@example.com']). Leave empty to deny unauthenticated invocation by default."
  type        = list(string)
  default     = []
}

variable "min_instance_count" {
  description = "Minimum Cloud Run instances (set to 1 in production to avoid cold starts)."
  type        = number
  default     = 0
}

variable "max_instance_count" {
  description = "Maximum Cloud Run instances for autoscaling."
  type        = number
  default     = 10
}

variable "enable_ai_search_rerank" {
  description = "Set true if deploying the Preview AI.SEARCH rerank => TRUE variant (enables Discovery Engine API and grants viewer role)."
  type        = bool
  default     = false
}

variable "enable_knowledge_catalog" {
  description = "Set true to enable Knowledge Catalog (Dataplex) API and optional IAM bindings for Looker metadata sync and Remote MCP."
  type        = bool
  default     = false
}

variable "knowledge_catalog_agent_members" {
  description = "IAM principals (users, groups, or agent service accounts) granted roles/mcp.toolUser and roles/dataplex.catalogViewer when enable_knowledge_catalog = true."
  type        = list(string)
  default     = []
}

variable "looker_core_service_agent" {
  description = "Optional Looker (Google Cloud core) service agent email (service-<PROJECT_NUMBER>@gcp-sa-looker.iam.gserviceaccount.com) if configuring Knowledge Catalog Looker metadata integration."
  type        = string
  default     = ""
}

variable "labels" {
  description = "Common resource labels applied to provisioned Google Cloud resources."
  type        = map(string)
  default = {
    app        = "company-brain"
    component  = "search-mcp"
    managed_by = "terraform"
  }
}
