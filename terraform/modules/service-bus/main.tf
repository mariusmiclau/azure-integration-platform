# -----------------------------------------------------------------------------
# Service Bus Module
#
# Central message broker for the integration platform.
# Implements hub-and-spoke messaging with:
# - Queues for point-to-point reliable delivery
# - Topics with filtered subscriptions for pub/sub fanout
# - Dead-letter queues for failed message handling
# - Diagnostic logging to Log Analytics
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "sku" { type = string }
variable "capacity" { type = number }
variable "tags" { type = map(string) }

variable "queues" {
  type = map(object({
    max_delivery_count          = optional(number, 10)
    lock_duration               = optional(string, "PT1M")
    max_size_in_megabytes       = optional(number, 1024)
    enable_dead_lettering       = optional(bool, true)
    enable_duplicate_detection  = optional(bool, true)
    duplicate_detection_window  = optional(string, "PT10M")
    default_message_ttl         = optional(string, "P14D")
    enable_partitioning         = optional(bool, false)
  }))
  default = {}
}

variable "topics" {
  type = map(object({
    max_size_in_megabytes       = optional(number, 1024)
    enable_duplicate_detection  = optional(bool, true)
    enable_partitioning         = optional(bool, false)
    default_message_ttl         = optional(string, "P14D")
    subscriptions = map(object({
      max_delivery_count    = optional(number, 10)
      lock_duration         = optional(string, "PT1M")
      enable_dead_lettering = optional(bool, true)
      sql_filter            = optional(string, null)
    }))
  }))
  default = {}
}

variable "subnet_id" { type = string }
variable "private_dns_zone_id" { type = string }
variable "enable_private_endpoint" { type = bool }
variable "log_analytics_workspace_id" { type = string }

# -----------------------------------------------------------------------------
# Service Bus Namespace
# -----------------------------------------------------------------------------

resource "azurerm_servicebus_namespace" "main" {
  name                = "sb-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.sku
  capacity            = var.sku == "Premium" ? var.capacity : 0

  minimum_tls_version = "1.2"

  # Premium tier features
  premium_messaging_partitions = var.sku == "Premium" ? 1 : 0

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Queues
# -----------------------------------------------------------------------------

resource "azurerm_servicebus_queue" "queues" {
  for_each = var.queues

  name         = each.key
  namespace_id = azurerm_servicebus_namespace.main.id

  max_delivery_count                   = each.value.max_delivery_count
  lock_duration                        = each.value.lock_duration
  max_size_in_megabytes                = each.value.max_size_in_megabytes
  dead_lettering_on_message_expiration = each.value.enable_dead_lettering
  requires_duplicate_detection         = each.value.enable_duplicate_detection
  duplicate_detection_history_time_window = each.value.enable_duplicate_detection ? each.value.duplicate_detection_window : null
  default_message_ttl                  = each.value.default_message_ttl
  enable_partitioning                  = each.value.enable_partitioning

  # Enable batched operations for throughput
  enable_batched_operations = true
}

# -----------------------------------------------------------------------------
# Topics and Subscriptions
# -----------------------------------------------------------------------------

resource "azurerm_servicebus_topic" "topics" {
  for_each = var.topics

  name         = each.key
  namespace_id = azurerm_servicebus_namespace.main.id

  max_size_in_megabytes                = each.value.max_size_in_megabytes
  requires_duplicate_detection         = each.value.enable_duplicate_detection
  enable_partitioning                  = each.value.enable_partitioning
  default_message_ttl                  = each.value.default_message_ttl
  enable_batched_operations            = true
}

locals {
  # Flatten topic subscriptions for iteration
  topic_subscriptions = flatten([
    for topic_name, topic in var.topics : [
      for sub_name, sub in topic.subscriptions : {
        topic_name         = topic_name
        subscription_name  = sub_name
        max_delivery_count = sub.max_delivery_count
        lock_duration      = sub.lock_duration
        enable_dead_lettering = sub.enable_dead_lettering
        sql_filter         = sub.sql_filter
      }
    ]
  ])
}

resource "azurerm_servicebus_subscription" "subscriptions" {
  for_each = {
    for sub in local.topic_subscriptions : "${sub.topic_name}-${sub.subscription_name}" => sub
  }

  name     = each.value.subscription_name
  topic_id = azurerm_servicebus_topic.topics[each.value.topic_name].id

  max_delivery_count                   = each.value.max_delivery_count
  lock_duration                        = each.value.lock_duration
  dead_lettering_on_message_expiration = each.value.enable_dead_lettering
}

resource "azurerm_servicebus_subscription_rule" "filters" {
  for_each = {
    for sub in local.topic_subscriptions : "${sub.topic_name}-${sub.subscription_name}" => sub
    if sub.sql_filter != null
  }

  name            = "${each.value.subscription_name}-filter"
  subscription_id = azurerm_servicebus_subscription.subscriptions["${each.value.topic_name}-${each.value.subscription_name}"].id

  filter_type = "SqlFilter"
  sql_filter  = each.value.sql_filter
}

# -----------------------------------------------------------------------------
# Private Endpoint
# -----------------------------------------------------------------------------

resource "azurerm_private_endpoint" "servicebus" {
  count = var.enable_private_endpoint ? 1 : 0

  name                = "pe-${var.name_prefix}-sb"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_id

  private_service_connection {
    name                           = "psc-servicebus"
    private_connection_resource_id = azurerm_servicebus_namespace.main.id
    is_manual_connection           = false
    subresource_names              = ["namespace"]
  }

  private_dns_zone_group {
    name                 = "dns-zone-group"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Diagnostic Settings
# -----------------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "servicebus" {
  name                       = "diag-servicebus"
  target_resource_id         = azurerm_servicebus_namespace.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "OperationalLogs"
  }

  enabled_log {
    category = "VNetAndIPFilteringLogs"
  }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "namespace_id" {
  value = azurerm_servicebus_namespace.main.id
}

output "namespace_endpoint" {
  value = azurerm_servicebus_namespace.main.endpoint
}

output "primary_connection_string" {
  value     = azurerm_servicebus_namespace.main.default_primary_connection_string
  sensitive = true
}

output "queue_ids" {
  value = { for k, v in azurerm_servicebus_queue.queues : k => v.id }
}

output "topic_ids" {
  value = { for k, v in azurerm_servicebus_topic.topics : k => v.id }
}
