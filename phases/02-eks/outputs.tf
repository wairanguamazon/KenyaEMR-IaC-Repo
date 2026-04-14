output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS cluster API endpoint"
  value       = module.eks.cluster_endpoint
}

output "cluster_certificate_authority" {
  description = "Base64 encoded cluster CA certificate"
  value       = module.eks.cluster_certificate_authority
}

output "node_security_group_id" {
  description = "Security group ID of the EKS cluster (used by RDS)"
  value       = module.eks.node_security_group_id
}

output "node_role_arn" {
  description = "IAM role ARN of the node group"
  value       = module.eks.node_role_arn
}

output "lb_controller_role_arn" {
  description = "IAM role ARN for the AWS Load Balancer Controller"
  value       = module.eks.lb_controller_role_arn
}

output "secrets_csi_role_arn" {
  description = "IAM role ARN for the Secrets Store CSI driver"
  value       = module.eks.secrets_csi_role_arn
}

output "oidc_provider_arn" {
  description = "ARN of the OIDC provider for IRSA"
  value       = module.eks.oidc_provider_arn
}
