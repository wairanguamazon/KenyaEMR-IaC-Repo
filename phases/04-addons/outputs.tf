output "mbagathi_secret_name" {
  description = "Secrets Manager secret name for mbagathicrh"
  value       = module.mbagathi_secrets.secret_name
}

output "mbagathi_db_password" {
  description = "Database password for mbagathicrh"
  value       = module.mbagathi_secrets.db_password
  sensitive   = true
}

output "kayole_secret_name" {
  description = "Secrets Manager secret name for kayolesch"
  value       = module.kayole_secrets.secret_name
}

output "kayole_db_password" {
  description = "Database password for kayolesch"
  value       = module.kayole_secrets.db_password
  sensitive   = true
}
