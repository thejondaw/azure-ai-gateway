output "subnet_ids" {
  description = "apim | app | pe -> subnet ID"
  value       = { for key, subnet in azurerm_subnet.main : key => subnet.id }
}

output "private_endpoint_ips" {
  description = "key -> private IP"
  value       = { for key, pe in azurerm_private_endpoint.main : key => pe.private_service_connection[0].private_ip_address }
}
