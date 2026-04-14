variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-west-3"
}

variable "backend_image" {
  description = "Backend Docker image for tenants"
  type        = string
  default     = "hakeemraj/kenyaemr-backend:latest"
}

variable "frontend_image" {
  description = "Frontend Docker image for tenants"
  type        = string
  default     = "hakeemraj/kenyaemr-frontend:latest"
}
