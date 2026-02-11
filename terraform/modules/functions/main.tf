# -----------------------------------------------------------------------------
# Azure Functions Module
#
# Serverless compute for integration logic:
# - HTTP triggers for API endpoints
# - Service Bus triggers for message processing
# - Event Grid triggers for event handling
# - Timer triggers for scheduled jobs
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "runtime" { type = string }
variable "python_version" { type = string }
variable "service_bus_connection_string" {
  type      = string
  sensitive = true
}
variable "cosmosdb_connection_string" {
  type      = string
  sensitive = true
}
variable "storage_account_name" { type = string }
variable "storage_account_access_key" {
  type      = string
  sensitive = true
}
variable "subnet_id" { type = string }
variable "application_insights_connection_string" {
  type      = string
  sensitive = true
}
variable "key_vault_uri" { type = string }
variable "tags" { type = map(string) }

# -----------------------------------------------------------------------------
# App Service Plan (Consumption or Premium)
# -----------------------------------------------------------------------------

resource "azurerm_service_plan" "functions" {
  name                = "asp-${var.name_prefix}-func"
  location            = var.location
  resource_group_name = var.resource_group_name
  os_type             = "Linux"
  sku_name            = "Y1"  # Consumption plan

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Function App
# -----------------------------------------------------------------------------

resource "azurerm_linux_function_app" "main" {
  name                = "func-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  service_plan_id     = azurerm_service_plan.functions.id

  storage_account_name       = var.storage_account_name
  storage_account_access_key = var.storage_account_access_key

  # Managed Identity for Key Vault and other Azure service access
  identity {
    type = "SystemAssigned"
  }

  # VNet integration for secure outbound access
  virtual_network_subnet_id = var.subnet_id

  site_config {
    application_stack {
      python_version = var.python_version
    }

    # Scale settings
    elastic_instance_minimum = 0
    app_scale_limit          = 10

    # Health check
    health_check_path = "/api/health"

    # CORS for developer portal
    cors {
      allowed_origins = ["*"]
    }

    application_insights_connection_string = var.application_insights_connection_string
  }

  app_settings = {
    # Runtime
    "FUNCTIONS_WORKER_RUNTIME"       = var.runtime
    "AzureWebJobsFeatureFlags"       = "EnableWorkerIndexing"
    "PYTHON_ENABLE_WORKER_EXTENSIONS" = "1"

    # Integration connections (Key Vault references in production)
    "ServiceBusConnection"  = var.service_bus_connection_string
    "CosmosDBConnection"    = var.cosmosdb_connection_string
    "KEY_VAULT_URI"         = var.key_vault_uri

    # Application settings
    "ENVIRONMENT"           = split("-", var.name_prefix)[1]
    "MAX_RETRY_COUNT"       = "3"
    "DEAD_LETTER_ON_FAILURE" = "true"
  }

  # Deployment slots for zero-downtime updates
  sticky_settings {
    app_setting_names = ["ENVIRONMENT"]
  }

  tags = var.tags

  lifecycle {
    ignore_changes = [
      # Ignore changes made by deployment pipelines
      app_settings["WEBSITE_RUN_FROM_PACKAGE"],
    ]
  }
}

# -----------------------------------------------------------------------------
# Deployment Slot (Staging)
# -----------------------------------------------------------------------------

resource "azurerm_linux_function_app_slot" "staging" {
  name                 = "staging"
  function_app_id      = azurerm_linux_function_app.main.id
  storage_account_name = var.storage_account_name

  site_config {
    application_stack {
      python_version = var.python_version
    }

    application_insights_connection_string = var.application_insights_connection_string
  }

  app_settings = {
    "FUNCTIONS_WORKER_RUNTIME"       = var.runtime
    "AzureWebJobsFeatureFlags"       = "EnableWorkerIndexing"
    "ServiceBusConnection"           = var.service_bus_connection_string
    "CosmosDBConnection"             = var.cosmosdb_connection_string
    "KEY_VAULT_URI"                  = var.key_vault_uri
    "ENVIRONMENT"                    = "staging"
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "function_app_id" {
  value = azurerm_linux_function_app.main.id
}

output "default_hostname" {
  value = azurerm_linux_function_app.main.default_hostname
}

output "principal_id" {
  value = azurerm_linux_function_app.main.identity[0].principal_id
}
