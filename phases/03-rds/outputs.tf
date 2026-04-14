output "rds_endpoint" {
  description = "RDS instance endpoint (host:port)"
  value       = module.rds.rds_endpoint
}

output "rds_address" {
  description = "RDS instance hostname"
  value       = module.rds.rds_address
}

output "rds_master_secret_arn" {
  description = "ARN of the Secrets Manager secret for the RDS master password"
  value       = module.rds.rds_master_secret_arn
}

output "rds_security_group_id" {
  description = "Security group ID of the RDS instance"
  value       = module.rds.rds_security_group_id
}
