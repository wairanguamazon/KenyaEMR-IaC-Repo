# Phase 2: EKS Cluster + Node Group + OIDC/IRSA + Access Entries
# Depends on: Phase 1 (VPC)
# Deploy:  terraform apply (after 01-vpc)
# Destroy: terraform destroy (after phases 03-05 are destroyed)

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# --- Read VPC outputs from Phase 1 ---

data "terraform_remote_state" "vpc" {
  backend = "local"
  config = {
    path = "${path.module}/../01-vpc/terraform.tfstate"
  }
}

# --- EKS ---

module "eks" {
  source                  = "../../modules/eks"
  cluster_name            = var.cluster_name
  cluster_version         = var.cluster_version
  vpc_id                  = data.terraform_remote_state.vpc.outputs.vpc_id
  private_subnet_ids      = data.terraform_remote_state.vpc.outputs.private_subnet_ids
  node_instance_types     = var.node_instance_types
  node_desired_size       = var.node_desired_size
  node_min_size           = var.node_min_size
  node_max_size           = var.node_max_size
  cluster_admin_user_arns = var.cluster_admin_user_arns
  cluster_admin_role_arns = var.cluster_admin_role_arns
}
