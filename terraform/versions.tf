terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  # Backend parcial: o bucket entra via -backend-config (scripts/10-terraform.sh).
  # Assim o nome do bucket (que depende do projeto) não fica no Git.
  backend "gcs" {
    prefix = "f2m-gke"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
