# -----------------------------------------------------------------------------
# Global Variables
# -----------------------------------------------------------------------------

variable "project_name" {
  type        = string
  description = "Project name used for resource naming"
  default     = "intplatform"

  validation {
    condition     = can(regex("^[a-z0-9]{3,16}$", var.project_name))
    error_message = "Project name must be 3-16 lowercase alphanumeric characters."
  }
}

variable "environment" {
  type        = string
  description = "Environment name (dev, staging, prod)"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}

variable "location" {
  type        = string
  description = "Azure region for all resources"
  default     = "uksouth"
}

variable "tags" {
  type        = map(string)
  description = "Tags applied to all resources"
  default     = {}
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

variable "vnet_address_space" {
  type        = string
  description = "Address space for the hub VNet"
  default     = "10.0.0.0/16"
}

variable "enable_private_endpoints" {
  type        = bool
  description = "Enable private endpoints for all services (recommended for staging/prod)"
  default     = false
}

# -----------------------------------------------------------------------------
# API Management
# -----------------------------------------------------------------------------

variable "apim_sku" {
  type        = string
  description = "APIM SKU: Consumption, Developer, Standard, Premium"
  default     = "Consumption"

  validation {
    condition     = contains(["Consumption", "Developer", "Standard", "Premium"], var.apim_sku)
    error_message = "APIM SKU must be Consumption, Developer, Standard, or Premium."
  }
}

variable "apim_publisher_name" {
  type        = string
  description = "Publisher name for APIM"
  default     = "Integration Platform"
}

variable "apim_publisher_email" {
  type        = string
  description = "Publisher email for APIM"
}

# -----------------------------------------------------------------------------
# Service Bus
# -----------------------------------------------------------------------------

variable "servicebus_sku" {
  type        = string
  description = "Service Bus SKU: Basic, Standard, Premium"
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.servicebus_sku)
    error_message = "Service Bus SKU must be Basic, Standard, or Premium."
  }
}

variable "servicebus_capacity" {
  type        = number
  description = "Premium tier messaging units (1, 2, 4, 8, 16). Only applies to Premium SKU."
  default     = 1
}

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
  description = "Map of Service Bus queues to create"
  default = {
    "order-processing" = {
      max_delivery_count = 5
      lock_duration      = "PT2M"
    }
    "notification-outbound" = {
      max_delivery_count = 3
      lock_duration      = "PT30S"
    }
    "file-processing" = {
      max_delivery_count = 10
      lock_duration      = "PT5M"
    }
    "dead-letter-audit" = {
      max_delivery_count         = 1
      enable_duplicate_detection = false
      default_message_ttl        = "P30D"
    }
  }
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
  description = "Map of Service Bus topics with subscriptions"
  default = {
    "order-events" = {
      subscriptions = {
        "warehouse-handler" = {
          sql_filter = "eventType = 'OrderCreated' OR eventType = 'OrderUpdated'"
        }
        "notification-handler" = {
          sql_filter         = "eventType = 'OrderCompleted' OR eventType = 'OrderFailed'"
          max_delivery_count = 3
        }
        "analytics-handler" = {
          sql_filter = "1=1"
        }
      }
    }
    "client-events" = {
      subscriptions = {
        "erp-sync" = {
          sql_filter     = "clientType = 'SAP' OR clientType = 'Oracle'"
          lock_duration  = "PT3M"
        }
        "audit-logger" = {
          sql_filter = "1=1"
        }
      }
    }
  }
}

# -----------------------------------------------------------------------------
# Functions
# -----------------------------------------------------------------------------

variable "functions_runtime" {
  type        = string
  description = "Functions runtime stack"
  default     = "python"
}

variable "functions_python_version" {
  type        = string
  description = "Python version for Functions runtime"
  default     = "3.11"
}

# -----------------------------------------------------------------------------
# CosmosDB
# -----------------------------------------------------------------------------

variable "cosmosdb_consistency_level" {
  type        = string
  description = "CosmosDB consistency level"
  default     = "Session"

  validation {
    condition     = contains(["Eventual", "ConsistentPrefix", "Session", "BoundedStaleness", "Strong"], var.cosmosdb_consistency_level)
    error_message = "Must be a valid CosmosDB consistency level."
  }
}

variable "cosmosdb_enable_autoscale" {
  type        = bool
  description = "Enable autoscale throughput for CosmosDB containers"
  default     = true
}

variable "cosmosdb_max_throughput" {
  type        = number
  description = "Maximum autoscale throughput (RU/s)"
  default     = 4000
}

# -----------------------------------------------------------------------------
# Monitoring
# -----------------------------------------------------------------------------

variable "log_retention_days" {
  type        = number
  description = "Log Analytics workspace retention in days"
  default     = 90
}

variable "alert_email" {
  type        = string
  description = "Email address for alert notifications"
}

variable "enable_grafana" {
  type        = bool
  description = "Deploy Azure Managed Grafana for dashboards"
  default     = false
}
