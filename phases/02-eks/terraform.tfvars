aws_region          = "eu-west-3"
cluster_name        = "kenyaemr-cluster"
cluster_version     = "1.34"
node_instance_types = ["m5.large"]
node_desired_size   = 2
node_min_size       = 1
node_max_size       = 4

cluster_admin_user_arns = [
  "arn:aws:iam::523811661303:user/maccli",
]

cluster_admin_role_arns = [
  "arn:aws:iam::523811661303:role/Admin",
]
