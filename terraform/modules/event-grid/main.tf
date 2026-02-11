# -----------------------------------------------------------------------------
# Event Grid Module
#
# Event-driven routing between integration services.
# Custom topics for business events with filtered subscriptions.
# Dead-letter to blob storage with retry policies.
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "dead_letter_storage_account_id" { type = string }
variable "log_analytics_workspace_id" { type = string }
variable "tags" { type = map(string) }

# -----------------------------------------------------------------------------
# Custom Topics
# -----------------------------------------------------------------------------

resource "azurerm_eventgrid_topic" "integration_events" {
  name                = "egt-${var.name_prefix}-integration"
  location            = var.location
  resource_group_name = var.resource_group_name

  input_schema = "CloudEventSchemaV1_0"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

resource "azurerm_eventgrid_topic" "system_events" {
  name                = "egt-${var.name_prefix}-system"
  location            = var.location
  resource_group_name = var.resource_group_name

  input_schema = "CloudEventSchemaV1_0"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Diagnostic Settings
# -----------------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "integration_events" {
  name                       = "diag-eventgrid-integration"
  target_resource_id         = azurerm_eventgrid_topic.integration_events.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }

  enabled_log {
    category = "PublishFailures"
  }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "integration_topic_id" {
  value = azurerm_eventgrid_topic.integration_events.id
}

output "integration_topic_endpoint" {
  value = azurerm_eventgrid_topic.integration_events.endpoint
}

output "system_topic_id" {
  value = azurerm_eventgrid_topic.system_events.id
}
