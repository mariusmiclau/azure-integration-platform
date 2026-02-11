# -----------------------------------------------------------------------------
# Azure Integration Platform - Root Module
#
# Composes all modules into a complete integration platform.
# Each module is independently configurable via variables.
# -----------------------------------------------------------------------------

locals {
  name_prefix = "${var.project_name}-${var.environment}"

  default_tags = merge(var.tags, {
    project     = var.project_name
    environment = var.environment
    managed_by  = "terraform"
    repository  = "azure-integration-platform"
  })
}

# -----------------------------------------------------------------------------
# Resource Group
# -----------------------------------------------------------------------------

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.default_tags
}

# -----------------------------------------------------------------------------
# Networking - Hub VNet with subnets for each service
# -----------------------------------------------------------------------------

module "networking" {
  source = "./modules/networking"

  resource_group_name  = azurerm_resource_group.main.name
  location             = var.location
  name_prefix          = local.name_prefix
  vnet_address_space   = var.vnet_address_space
  enable_private_endpoints = var.enable_private_endpoints
  tags                 = local.default_tags
}

# -----------------------------------------------------------------------------
# Service Bus - Message broker (hub of hub-and-spoke)
# -----------------------------------------------------------------------------

module "service_bus" {
  source = "./modules/service-bus"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name_prefix         = local.name_prefix
  sku                 = var.servicebus_sku
  capacity            = var.servicebus_capacity
  queues              = var.queues
  topics              = var.topics

  # Private networking
  subnet_id                = module.networking.private_endpoints_subnet_id
  private_dns_zone_id      = module.networking.servicebus_private_dns_zone_id
  enable_private_endpoint  = var.enable_private_endpoints

  # Monitoring
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# API Management - External and partner API gateway
# -----------------------------------------------------------------------------

module "api_management" {
  source = "./modules/api-management"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name_prefix         = local.name_prefix
  sku                 = var.apim_sku
  publisher_name      = var.apim_publisher_name
  publisher_email     = var.apim_publisher_email

  # Integration references
  function_app_url       = module.functions.default_hostname
  service_bus_endpoint   = module.service_bus.namespace_endpoint

  # Networking
  subnet_id              = module.networking.apim_subnet_id

  # Monitoring
  application_insights_id             = module.monitoring.application_insights_id
  application_insights_instrumentation_key = module.monitoring.instrumentation_key

  # Secrets
  key_vault_id = azurerm_key_vault.main.id

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# Azure Functions - Serverless compute for integration logic
# -----------------------------------------------------------------------------

module "functions" {
  source = "./modules/functions"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name_prefix         = local.name_prefix
  runtime             = var.functions_runtime
  python_version      = var.functions_python_version

  # Integration references
  service_bus_connection_string = module.service_bus.primary_connection_string
  cosmosdb_connection_string   = module.cosmos_db.connection_string
  storage_account_name         = azurerm_storage_account.functions.name
  storage_account_access_key   = azurerm_storage_account.functions.primary_access_key

  # Networking
  subnet_id = module.networking.functions_subnet_id

  # Monitoring
  application_insights_connection_string = module.monitoring.connection_string

  # Identity
  key_vault_uri = azurerm_key_vault.main.vault_uri

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# Event Grid - Event-driven routing between services
# -----------------------------------------------------------------------------

module "event_grid" {
  source = "./modules/event-grid"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name_prefix         = local.name_prefix

  # Dead-letter storage
  dead_letter_storage_account_id = azurerm_storage_account.functions.id

  # Monitoring
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# CosmosDB - Transaction and state store
# -----------------------------------------------------------------------------

module "cosmos_db" {
  source = "./modules/cosmos-db"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name_prefix         = local.name_prefix
  consistency_level   = var.cosmosdb_consistency_level
  enable_autoscale    = var.cosmosdb_enable_autoscale
  max_throughput      = var.cosmosdb_max_throughput

  # Private networking
  subnet_id               = module.networking.private_endpoints_subnet_id
  private_dns_zone_id     = module.networking.cosmosdb_private_dns_zone_id
  enable_private_endpoint = var.enable_private_endpoints

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# Monitoring - Observability stack
# -----------------------------------------------------------------------------

module "monitoring" {
  source = "./modules/monitoring"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name_prefix         = local.name_prefix
  retention_days      = var.log_retention_days
  alert_email         = var.alert_email
  enable_grafana      = var.enable_grafana

  # Resources to monitor
  service_bus_namespace_id = module.service_bus.namespace_id
  function_app_id          = module.functions.function_app_id
  apim_id                  = module.api_management.apim_id
  cosmosdb_account_id      = module.cosmos_db.account_id

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# Key Vault - Secrets and certificate management
# -----------------------------------------------------------------------------

resource "azurerm_key_vault" "main" {
  name                = "kv-${local.name_prefix}"
  location            = var.location
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.current.tenant_id

  sku_name                  = "standard"
  soft_delete_retention_days = 90
  purge_protection_enabled   = var.environment == "prod"

  enable_rbac_authorization = true

  network_acls {
    bypass         = "AzureServices"
    default_action = var.enable_private_endpoints ? "Deny" : "Allow"
  }

  tags = local.default_tags
}

# -----------------------------------------------------------------------------
# Storage Account - Functions runtime and file processing
# -----------------------------------------------------------------------------

resource "azurerm_storage_account" "functions" {
  name                     = "st${var.project_name}${var.environment}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = var.environment == "prod" ? "GRS" : "LRS"

  min_tls_version = "TLS1_2"

  blob_properties {
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  tags = local.default_tags
}

# Storage containers for file processing
resource "azurerm_storage_container" "inbound" {
  name                  = "inbound"
  storage_account_name  = azurerm_storage_account.functions.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "outbound" {
  name                  = "outbound"
  storage_account_name  = azurerm_storage_account.functions.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "archive" {
  name                  = "archive"
  storage_account_name  = azurerm_storage_account.functions.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "dead-letter" {
  name                  = "dead-letter"
  storage_account_name  = azurerm_storage_account.functions.name
  container_access_type = "private"
}

# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------

data "azurerm_client_config" "current" {}
