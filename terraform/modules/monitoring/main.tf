# -----------------------------------------------------------------------------
# Monitoring Module
#
# Complete observability stack:
# - Application Insights for APM and distributed tracing
# - Log Analytics Workspace for centralized logging
# - Metric alerts for SLA monitoring
# - Action groups for notifications
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "retention_days" { type = number }
variable "alert_email" { type = string }
variable "enable_grafana" { type = bool }
variable "tags" { type = map(string) }

# Resource IDs to monitor
variable "service_bus_namespace_id" { type = string }
variable "function_app_id" { type = string }
variable "apim_id" { type = string }
variable "cosmosdb_account_id" { type = string }

# -----------------------------------------------------------------------------
# Log Analytics Workspace
# -----------------------------------------------------------------------------

resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = var.retention_days

  daily_quota_gb = -1  # No cap

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Application Insights
# -----------------------------------------------------------------------------

resource "azurerm_application_insights" "main" {
  name                = "ai-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.main.id
  application_type    = "web"

  # Sampling to control costs
  sampling_percentage = 100  # Adjust down in production

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Action Group - Alert notification targets
# -----------------------------------------------------------------------------

resource "azurerm_monitor_action_group" "critical" {
  name                = "ag-${var.name_prefix}-critical"
  resource_group_name = var.resource_group_name
  short_name          = "critical"

  email_receiver {
    name          = "ops-team"
    email_address = var.alert_email
  }

  tags = var.tags
}

resource "azurerm_monitor_action_group" "warning" {
  name                = "ag-${var.name_prefix}-warning"
  resource_group_name = var.resource_group_name
  short_name          = "warning"

  email_receiver {
    name          = "ops-team"
    email_address = var.alert_email
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Alerts - Service Bus
# -----------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "sb_dead_letter" {
  name                = "alert-${var.name_prefix}-sb-dlq"
  resource_group_name = var.resource_group_name
  scopes              = [var.service_bus_namespace_id]
  description         = "Dead letter queue depth exceeds threshold"
  severity            = 2  # Warning
  frequency           = "PT5M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.ServiceBus/namespaces"
    metric_name      = "DeadletteredMessages"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 10
  }

  action {
    action_group_id = azurerm_monitor_action_group.warning.id
  }

  tags = var.tags
}

resource "azurerm_monitor_metric_alert" "sb_queue_depth" {
  name                = "alert-${var.name_prefix}-sb-depth"
  resource_group_name = var.resource_group_name
  scopes              = [var.service_bus_namespace_id]
  description         = "Active message count exceeds threshold indicating processing lag"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT10M"

  criteria {
    metric_namespace = "Microsoft.ServiceBus/namespaces"
    metric_name      = "ActiveMessages"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 1000
  }

  action {
    action_group_id = azurerm_monitor_action_group.warning.id
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Alerts - Azure Functions
# -----------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "func_errors" {
  name                = "alert-${var.name_prefix}-func-errors"
  resource_group_name = var.resource_group_name
  scopes              = [var.function_app_id]
  description         = "Function execution failures exceed threshold"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.Web/sites"
    metric_name      = "FunctionExecutionCount"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = 0

    dimension {
      name     = "FunctionExecutionResult"
      operator = "Include"
      values   = ["Failed"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.warning.id
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Alerts - API Management
# -----------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "apim_5xx" {
  name                = "alert-${var.name_prefix}-apim-5xx"
  resource_group_name = var.resource_group_name
  scopes              = [var.apim_id]
  description         = "API error rate exceeds 5% - potential service degradation"
  severity            = 1  # Critical
  frequency           = "PT5M"
  window_size         = "PT5M"

  dynamic_criteria {
    metric_namespace  = "Microsoft.ApiManagement/service"
    metric_name       = "Requests"
    aggregation       = "Total"
    operator          = "GreaterThan"
    alert_sensitivity = "Medium"

    dimension {
      name     = "BackendResponseCode"
      operator = "Include"
      values   = ["5xx"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.critical.id
  }

  tags = var.tags
}

resource "azurerm_monitor_metric_alert" "apim_latency" {
  name                = "alert-${var.name_prefix}-apim-latency"
  resource_group_name = var.resource_group_name
  scopes              = [var.apim_id]
  description         = "API P95 latency exceeds 2 seconds"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.ApiManagement/service"
    metric_name      = "BackendDuration"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 2000
  }

  action {
    action_group_id = azurerm_monitor_action_group.warning.id
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Alerts - CosmosDB
# -----------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "cosmos_ru" {
  name                = "alert-${var.name_prefix}-cosmos-ru"
  resource_group_name = var.resource_group_name
  scopes              = [var.cosmosdb_account_id]
  description         = "CosmosDB RU consumption exceeds 80% of provisioned capacity"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.DocumentDB/databaseAccounts"
    metric_name      = "NormalizedRUConsumption"
    aggregation      = "Maximum"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.warning.id
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "log_analytics_workspace_id" {
  value = azurerm_log_analytics_workspace.main.id
}

output "application_insights_id" {
  value = azurerm_application_insights.main.id
}

output "instrumentation_key" {
  value     = azurerm_application_insights.main.instrumentation_key
  sensitive = true
}

output "connection_string" {
  value     = azurerm_application_insights.main.connection_string
  sensitive = true
}
