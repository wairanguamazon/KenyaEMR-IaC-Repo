# Phase 3: RDS MySQL
# Depends on: Phase 1 (VPC), Phase 2 (EKS — for node security group)
# Deploy:  terraform apply (after 02-eks)
# Destroy: terraform destroy (after phases 04-05 are destroyed)

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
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

# --- RDS ---

module "rds" {
  source                     = "../../modules/rds"
  vpc_id                     = data.terraform_remote_state.vpc.outputs.vpc_id
  private_subnet_ids         = data.terraform_remote_state.vpc.outputs.private_subnet_ids
  eks_node_security_group_id = data.terraform_remote_state.eks.outputs.node_security_group_id
  db_instance_class          = var.db_instance_class
  kms_key_id                 = var.kms_key_id
}
