variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-west-3"
}

variable "rotation_lambda_arn" {
  description = "ARN of the Lambda function for Secrets Manager rotation (optional)"
  type        = string
  default     = null
}
