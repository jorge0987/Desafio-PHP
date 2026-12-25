output "configure_kubectl" {
  description = "Comando que configura o kubectl."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}
