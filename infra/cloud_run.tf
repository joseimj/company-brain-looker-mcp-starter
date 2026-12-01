resource "google_secret_manager_secret" "tools_yaml" {
  secret_id = "${var.service_name}-tools-yaml"
  project   = var.project_id
  labels    = var.labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "tools_yaml" {
  secret      = google_secret_manager_secret.tools_yaml.id
  secret_data = file("${path.module}/${var.tools_config_path}")
}

resource "google_cloud_run_v2_service" "mcp_search" {
  name                = var.service_name
  project             = var.project_id
  location            = var.region
  ingress             = var.cloud_run_ingress
  deletion_protection = false
  labels              = var.labels

  template {
    service_account                  = google_service_account.mcp_runtime.email
    timeout                          = "120s"
    max_instance_request_concurrency = 40

    scaling {
      min_instance_count = var.min_instance_count
      max_instance_count = var.max_instance_count
    }

    volumes {
      name = "toolbox-config"
      secret {
        secret = google_secret_manager_secret.tools_yaml.secret_id
        items {
          version = google_secret_manager_secret_version.tools_yaml.version
          path    = "tools.yaml"
        }
      }
    }

    containers {
      image = var.toolbox_image

      args = [
        "--config=/app/config/tools.yaml",
        "--address=0.0.0.0",
        "--port=8080",
        "--logging-format=JSON",
        "--allowed-origins=${local.effective_allowed_origins}",
        "--allowed-hosts=${local.effective_allowed_hosts}",
        "--disable-reload",
      ]

      ports {
        name           = "http1"
        container_port = 8080
      }

      env {
        name  = "GCP_PROJECT_ID"
        value = var.project_id
      }

      env {
        name  = "BQ_LOCATION"
        value = var.bq_location
      }

      env {
        name  = "BQ_DATASET_ID"
        value = var.bq_dataset_id
      }

      env {
        name  = "IDENTITY_PLATFORM_PROJECT_ID"
        value = var.identity_platform_project_id
      }

      env {
        name  = "TOOLBOX_URL"
        value = var.toolbox_public_url
      }

      volume_mounts {
        name       = "toolbox-config"
        mount_path = "/app/config"
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      startup_probe {
        initial_delay_seconds = 2
        timeout_seconds       = 3
        period_seconds        = 5
        failure_threshold     = 6
        tcp_socket {
          port = 8080
        }
      }

      liveness_probe {
        initial_delay_seconds = 10
        timeout_seconds       = 3
        period_seconds        = 30
        failure_threshold     = 3
        tcp_socket {
          port = 8080
        }
      }
    }
  }

  depends_on = [
    google_project_service.apis,
    google_secret_manager_secret_iam_member.mcp_tools_secret_accessor,
    google_secret_manager_secret_version.tools_yaml,
  ]
}
