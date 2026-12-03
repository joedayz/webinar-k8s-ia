output "cluster_name" {
  value = module.eks.cluster_name
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "bedrock_role_arn" {
  value = aws_iam_role.bedrock_invoke.arn
}
