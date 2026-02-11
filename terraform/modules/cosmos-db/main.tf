# -----------------------------------------------------------------------------
# CosmosDB Module
#
# Transaction and state store for the integration platform.
# SQL API with configurable consistency, autoscale, and indexing.
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "consistency_level" { type = string }
variable "enable_autoscale" { type = bool }
variable "max_throughput" { type = number }
variable "subnet_id" { type = string }
variable "private_dns_zone_id" { type = string }
variable "enable_private_endpoint" { type = bool }
variable "tags" { type = map(string) }

# -----------------------------------------------------------------------------
# CosmosDB Account
# -----------------------------------------------------------------------------

resource "azurerm_cosmosdb_account" "main" {
  name                = "cosmos-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  offer_type          = "Standard"

  # Consistency policy
  consistency_policy {
    consistency_level = var.consistency_level
  }

  # Single region for non-prod, multi-region for prod
  geo_location {
    location          = var.location
    failover_priority = 0
  }

  # Security
  public_network_access_enabled    = var.enable_private_endpoint ? false : true
  is_virtual_network_filter_enabled = var.enable_private_endpoint

  # Backup policy
  backup {
    type                = "Periodic"
    interval_in_minutes = 240
    retention_in_hours  = 720
    storage_redundancy  = "Local"
  }

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Database
# -----------------------------------------------------------------------------

resource "azurerm_cosmosdb_sql_database" "integration" {
  name                = "integration-db"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
}

# -----------------------------------------------------------------------------
# Containers
# -----------------------------------------------------------------------------

# Transaction log - stores all integration transactions
resource "azurerm_cosmosdb_sql_container" "transactions" {
  name                = "transactions"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
  database_name       = azurerm_cosmosdb_sql_database.integration.name

  partition_key_paths = ["/clientId"]

  dynamic "autoscale_settings" {
    for_each = var.enable_autoscale ? [1] : []
    content {
      max_throughput = var.max_throughput
    }
  }

  default_ttl = 7776000  # 90 days

  indexing_policy {
    indexing_mode = "consistent"

    included_path {
      path = "/clientId/?"
    }
    included_path {
      path = "/transactionType/?"
    }
    included_path {
      path = "/status/?"
    }
    included_path {
      path = "/createdAt/?"
    }

    excluded_path {
      path = "/payload/*"
    }

    composite_index {
      index {
        path  = "/clientId"
        order = "ascending"
      }
      index {
        path  = "/createdAt"
        order = "descending"
      }
    }
  }
}

# Client configuration - stores adapter configs per client
resource "azurerm_cosmosdb_sql_container" "client_config" {
  name                = "client-config"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
  database_name       = azurerm_cosmosdb_sql_database.integration.name

  partition_key_paths = ["/clientId"]

  # No autoscale needed - low volume config store
  throughput = 400

  indexing_policy {
    indexing_mode = "consistent"

    included_path {
      path = "/*"
    }
  }
}

# Event store - tracks integration events for audit
resource "azurerm_cosmosdb_sql_container" "events" {
  name                = "events"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
  database_name       = azurerm_cosmosdb_sql_database.integration.name

  partition_key_paths = ["/eventType"]

  dynamic "autoscale_settings" {
    for_each = var.enable_autoscale ? [1] : []
    content {
      max_throughput = var.max_throughput
    }
  }

  default_ttl = 15552000  # 180 days

  indexing_policy {
    indexing_mode = "consistent"

    included_path {
      path = "/eventType/?"
    }
    included_path {
      path = "/timestamp/?"
    }
    included_path {
      path = "/sourceSystem/?"
    }

    excluded_path {
      path = "/data/*"
    }
  }
}

# -----------------------------------------------------------------------------
# Private Endpoint
# -----------------------------------------------------------------------------

resource "azurerm_private_endpoint" "cosmosdb" {
  count = var.enable_private_endpoint ? 1 : 0

  name                = "pe-${var.name_prefix}-cosmos"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_id

  private_service_connection {
    name                           = "psc-cosmosdb"
    private_connection_resource_id = azurerm_cosmosdb_account.main.id
    is_manual_connection           = false
    subresource_names              = ["Sql"]
  }

  private_dns_zone_group {
    name                 = "dns-zone-group"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "account_id" {
  value = azurerm_cosmosdb_account.main.id
}

output "connection_string" {
  value     = azurerm_cosmosdb_account.main.primary_sql_connection_string
  sensitive = true
}

output "endpoint" {
  value = azurerm_cosmosdb_account.main.endpoint
}

output "database_name" {
  value = azurerm_cosmosdb_sql_database.integration.name
}
