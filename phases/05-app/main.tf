# Phase 5: Application — Tenant Helm Releases
# Depends on: Phase 2 (EKS), Phase 3 (RDS), Phase 4 (Addons + Secrets)
# Deploy:  terraform apply (after 04-addons)
# Destroy: terraform destroy FIRST (before all other phases)

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# --- Read outputs from previous phases ---

data "terraform_remote_state" "eks" {
  backend = "local"
  config = {
    path = "${path.module}/../02-eks/terraform.tfstate"
  }
}

data "terraform_remote_state" "rds" {
  backend = "local"
  config = {
    path = "${path.module}/../03-rds/terraform.tfstate"
  }
}

data "terraform_remote_state" "addons" {
  backend = "local"
  config = {
    path = "${path.module}/../04-addons/terraform.tfstate"
  }
}

# --- Kubernetes & Helm providers ---

provider "kubernetes" {
  host                   = data.terraform_remote_state.eks.outputs.cluster_endpoint
  cluster_ca_certificate = base64decode(data.terraform_remote_state.eks.outputs.cluster_certificate_authority)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.terraform_remote_state.eks.outputs.cluster_name, "--region", var.aws_region]
  }
}

provider "helm" {
  kubernetes {
    host                   = data.terraform_remote_state.eks.outputs.cluster_endpoint
    cluster_ca_certificate = base64decode(data.terraform_remote_state.eks.outputs.cluster_certificate_authority)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.terraform_remote_state.eks.outputs.cluster_name, "--region", var.aws_region]
    }
  }
}

# --- Tenant Helm Releases ---

module "mbagathiemr" {
  source     = "../../modules/kenyaemr-tenant"
  chart_path = "${path.module}/../../charts/kenyaemr-tenant"

  tenant_name          = "mbagathicrh"
  db_schema            = "openmrs_mbagathicrh"
  db_host              = data.terraform_remote_state.rds.outputs.rds_address
  db_user              = "mbagathi_user"
  db_password          = data.terraform_remote_state.addons.outputs.mbagathi_db_password
  secret_name          = data.terraform_remote_state.addons.outputs.mbagathi_secret_name
  secrets_csi_role_arn = data.terraform_remote_state.eks.outputs.secrets_csi_role_arn
  backend_image        = var.backend_image
  frontend_image       = var.frontend_image
}

module "kayoleemr" {
  source     = "../../modules/kenyaemr-tenant"
  chart_path = "${path.module}/../../charts/kenyaemr-tenant"

  tenant_name          = "kayolesch"
  db_schema            = "openmrs_kayolesch"
  db_host              = data.terraform_remote_state.rds.outputs.rds_address
  db_user              = "kayole_user"
  db_password          = data.terraform_remote_state.addons.outputs.kayole_db_password
  secret_name          = data.terraform_remote_state.addons.outputs.kayole_secret_name
  secrets_csi_role_arn = data.terraform_remote_state.eks.outputs.secrets_csi_role_arn
  backend_image        = var.backend_image
  frontend_image       = var.frontend_image
}
