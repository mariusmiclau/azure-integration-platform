# -----------------------------------------------------------------------------
# Root Module Outputs
# -----------------------------------------------------------------------------

output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "apim_gateway_url" {
  value       = module.api_management.gateway_url
  description = "API Management gateway URL"
}

output "apim_developer_portal_url" {
  value       = module.api_management.developer_portal_url
  description = "API Management developer portal URL"
}

output "function_app_hostname" {
  value       = module.functions.default_hostname
  description = "Function App default hostname"
}

output "service_bus_endpoint" {
  value       = module.service_bus.namespace_endpoint
  description = "Service Bus namespace endpoint"
}

output "cosmosdb_endpoint" {
  value       = module.cosmos_db.endpoint
  description = "CosmosDB account endpoint"
}

output "key_vault_uri" {
  value       = azurerm_key_vault.main.vault_uri
  description = "Key Vault URI"
}

output "log_analytics_workspace_id" {
  value       = module.monitoring.log_analytics_workspace_id
  description = "Log Analytics Workspace ID"
}
