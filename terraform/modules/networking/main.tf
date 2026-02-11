# -----------------------------------------------------------------------------
# Networking Module
#
# Hub VNet with dedicated subnets for each integration service.
# Private DNS zones for private endpoint resolution.
# NSGs with least-privilege traffic rules.
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "vnet_address_space" { type = string }
variable "enable_private_endpoints" { type = bool }
variable "tags" { type = map(string) }

# -----------------------------------------------------------------------------
# Virtual Network
# -----------------------------------------------------------------------------

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.vnet_address_space]

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Subnets
# -----------------------------------------------------------------------------

# APIM subnet (requires dedicated subnet for VNet integration)
resource "azurerm_subnet" "apim" {
  name                 = "snet-apim"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.vnet_address_space, 8, 1)]  # /24
}

# Functions subnet (VNet integration for outbound traffic)
resource "azurerm_subnet" "functions" {
  name                 = "snet-functions"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.vnet_address_space, 8, 2)]

  delegation {
    name = "functions-delegation"
    service_delegation {
      name = "Microsoft.Web/serverFarms"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/action",
      ]
    }
  }
}

# Private endpoints subnet
resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.vnet_address_space, 8, 3)]

  private_endpoint_network_policies_enabled = true
}

# Management / jump box subnet
resource "azurerm_subnet" "management" {
  name                 = "snet-management"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.vnet_address_space, 8, 4)]
}

# -----------------------------------------------------------------------------
# Network Security Groups
# -----------------------------------------------------------------------------

resource "azurerm_network_security_group" "apim" {
  name                = "nsg-${var.name_prefix}-apim"
  location            = var.location
  resource_group_name = var.resource_group_name

  # Allow inbound HTTPS from internet
  security_rule {
    name                       = "AllowHTTPS"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "Internet"
    destination_address_prefix = "VirtualNetwork"
  }

  # Allow APIM management endpoint
  security_rule {
    name                       = "AllowAPIMManagement"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3443"
    source_address_prefix      = "ApiManagement"
    destination_address_prefix = "VirtualNetwork"
  }

  # Allow Azure Load Balancer
  security_rule {
    name                       = "AllowAzureLB"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "6390"
    source_address_prefix      = "AzureLoadBalancer"
    destination_address_prefix = "VirtualNetwork"
  }

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "apim" {
  subnet_id                 = azurerm_subnet.apim.id
  network_security_group_id = azurerm_network_security_group.apim.id
}

resource "azurerm_network_security_group" "functions" {
  name                = "nsg-${var.name_prefix}-functions"
  location            = var.location
  resource_group_name = var.resource_group_name

  # Functions subnet only needs outbound access
  # No inbound rules - traffic comes via APIM or Service Bus triggers

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "functions" {
  subnet_id                 = azurerm_subnet.functions.id
  network_security_group_id = azurerm_network_security_group.functions.id
}

# -----------------------------------------------------------------------------
# Private DNS Zones (for private endpoint resolution)
# -----------------------------------------------------------------------------

resource "azurerm_private_dns_zone" "servicebus" {
  count = var.enable_private_endpoints ? 1 : 0

  name                = "privatelink.servicebus.windows.net"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "servicebus" {
  count = var.enable_private_endpoints ? 1 : 0

  name                  = "link-servicebus"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.servicebus[0].name
  virtual_network_id    = azurerm_virtual_network.hub.id
}

resource "azurerm_private_dns_zone" "cosmosdb" {
  count = var.enable_private_endpoints ? 1 : 0

  name                = "privatelink.documents.azure.com"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "cosmosdb" {
  count = var.enable_private_endpoints ? 1 : 0

  name                  = "link-cosmosdb"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.cosmosdb[0].name
  virtual_network_id    = azurerm_virtual_network.hub.id
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "vnet_id" {
  value = azurerm_virtual_network.hub.id
}

output "apim_subnet_id" {
  value = azurerm_subnet.apim.id
}

output "functions_subnet_id" {
  value = azurerm_subnet.functions.id
}

output "private_endpoints_subnet_id" {
  value = azurerm_subnet.private_endpoints.id
}

output "servicebus_private_dns_zone_id" {
  value = var.enable_private_endpoints ? azurerm_private_dns_zone.servicebus[0].id : ""
}

output "cosmosdb_private_dns_zone_id" {
  value = var.enable_private_endpoints ? azurerm_private_dns_zone.cosmosdb[0].id : ""
}
