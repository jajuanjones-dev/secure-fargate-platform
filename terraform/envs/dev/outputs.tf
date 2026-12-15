output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "ecr_repository_url" {
  description = "Where Jenkins pushes images and Fargate pulls them from"
  value       = aws_ecr_repository.app.repository_url
}

output "app_url" {
  description = "Open this in your browser once the tasks are healthy"
  value       = "http://${aws_lb.app.dns_name}"
}

output "jenkins_instance_id" {
  description = "Use with Session Manager: no SSH, no open ports"
  value       = aws_instance.jenkins.id
}
