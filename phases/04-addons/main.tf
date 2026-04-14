# Phase 4: EKS Add-ons + LB Controller + Secrets CSI + Tenant Secrets
# Depends on: Phase 2 (EKS), Phase 3 (RDS)
# Deploy:  terraform apply (after 03-rds)
# Destroy: terraform destroy (after phase 05 is destroyed)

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
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# --- Read outputs from previous phases ---

data "terraform_remote_state" "vpc" {
  backend = "local"
  config = {
    path = "${path.module}/../01-vpc/terraform.tfstate"
  }
}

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

# --- Kubernetes & Helm providers (authenticate via EKS) ---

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

# --- EKS Add-ons (vpc-cni, coredns, kube-proxy) ---

module "eks_addons" {
  source       = "../../modules/eks-addons"
  cluster_name = data.terraform_remote_state.eks.outputs.cluster_name
}

# --- AWS Load Balancer Controller (Helm) ---

resource "helm_release" "aws_lb_controller" {
  name       = "aws-load-balancer-controller"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "1.11.0"

  set {
    name  = "clusterName"
    value = data.terraform_remote_state.eks.outputs.cluster_name
  }

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "aws-load-balancer-controller"
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = data.terraform_remote_state.eks.outputs.lb_controller_role_arn
  }

  set {
    name  = "region"
    value = var.aws_region
  }

  set {
    name  = "vpcId"
    value = data.terraform_remote_state.vpc.outputs.vpc_id
  }

  depends_on = [module.eks_addons]
}

# --- Secrets Store CSI Driver (Helm) ---

resource "helm_release" "secrets_store_csi" {
  name       = "secrets-store-csi-driver"
  namespace  = "kube-system"
  repository = "https://kubernetes-sigs.github.io/secrets-store-csi-driver/charts"
  chart      = "secrets-store-csi-driver"
  version    = "1.4.7"

  set {
    name  = "syncSecret.enabled"
    value = "true"
  }

  set {
    name  = "enableSecretRotation"
    value = "true"
  }

  # Configure tokenRequests so the CSI driver passes SA tokens to the AWS provider (required for IRSA)
  set {
    name  = "tokenRequests[0].audience"
    value = "sts.amazonaws.com"
  }

  depends_on = [module.eks_addons]
}

resource "helm_release" "secrets_store_csi_aws" {
  name       = "secrets-store-csi-driver-provider-aws"
  namespace  = "kube-system"
  repository = "https://aws.github.io/secrets-store-csi-driver-provider-aws"
  chart      = "secrets-store-csi-driver-provider-aws"

  # Disable the bundled CSI driver subchart — we install it separately above
  set {
    name  = "secrets-store-csi-driver.install"
    value = "false"
  }

  depends_on = [helm_release.secrets_store_csi]
}

# --- Tenant Secrets (Secrets Manager + 30-day rotation) ---

module "mbagathi_secrets" {
  source              = "../../modules/tenant-secrets"
  tenant_name         = "mbagathicrh"
  db_user             = "mbagathi_user"
  db_schema           = "openmrs_mbagathicrh"
  db_host             = data.terraform_remote_state.rds.outputs.rds_address
  rotation_lambda_arn = var.rotation_lambda_arn
}

module "kayole_secrets" {
  source              = "../../modules/tenant-secrets"
  tenant_name         = "kayolesch"
  db_user             = "kayole_user"
  db_schema           = "openmrs_kayolesch"
  db_host             = data.terraform_remote_state.rds.outputs.rds_address
  rotation_lambda_arn = var.rotation_lambda_arn
}
