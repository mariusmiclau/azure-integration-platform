# -----------------------------------------------------------------------------
# API Management Module
#
# External and partner API gateway with:
# - OAuth 2.0 JWT validation
# - Rate limiting and quota policies
# - Request/response transformation
# - Developer portal for self-service API consumption
# - Application Insights logging
# -----------------------------------------------------------------------------

variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "sku" { type = string }
variable "publisher_name" { type = string }
variable "publisher_email" { type = string }
variable "function_app_url" { type = string }
variable "service_bus_endpoint" { type = string }
variable "subnet_id" { type = string }
variable "application_insights_id" { type = string }
variable "application_insights_instrumentation_key" {
  type      = string
  sensitive = true
}
variable "key_vault_id" { type = string }
variable "tags" { type = map(string) }

# -----------------------------------------------------------------------------
# APIM Instance
# -----------------------------------------------------------------------------

resource "azurerm_api_management" "main" {
  name                = "apim-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  publisher_name      = var.publisher_name
  publisher_email     = var.publisher_email

  sku_name = var.sku == "Consumption" ? "Consumption_0" : "${var.sku}_1"

  identity {
    type = "SystemAssigned"
  }

  # VNet integration for non-Consumption tiers
  dynamic "virtual_network_configuration" {
    for_each = var.sku != "Consumption" ? [1] : []
    content {
      subnet_id = var.subnet_id
    }
  }

  virtual_network_type = var.sku != "Consumption" ? "External" : "None"

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Application Insights Logger
# -----------------------------------------------------------------------------

resource "azurerm_api_management_logger" "app_insights" {
  name                = "app-insights-logger"
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  resource_id         = var.application_insights_id

  application_insights {
    instrumentation_key = var.application_insights_instrumentation_key
  }
}

# -----------------------------------------------------------------------------
# Products (API groupings with access policies)
# -----------------------------------------------------------------------------

resource "azurerm_api_management_product" "partner" {
  product_id            = "partner-apis"
  api_management_name   = azurerm_api_management.main.name
  resource_group_name   = var.resource_group_name
  display_name          = "Partner APIs"
  description           = "APIs for external partner integrations"
  subscription_required = true
  approval_required     = true
  published             = true
}

resource "azurerm_api_management_product" "internal" {
  product_id            = "internal-apis"
  api_management_name   = azurerm_api_management.main.name
  resource_group_name   = var.resource_group_name
  display_name          = "Internal APIs"
  description           = "APIs for internal system integration"
  subscription_required = true
  approval_required     = false
  published             = true
}

# -----------------------------------------------------------------------------
# Product Policies
# -----------------------------------------------------------------------------

resource "azurerm_api_management_product_policy" "partner_policy" {
  product_id          = azurerm_api_management_product.partner.product_id
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name

  xml_content = <<-XML
    <policies>
      <inbound>
        <base />
        <!-- Rate limiting: 100 calls per minute per subscription -->
        <rate-limit calls="100" renewal-period="60" />
        <!-- Quota: 10,000 calls per day per subscription -->
        <quota calls="10000" renewal-period="86400" />
        <!-- Require valid JWT token -->
        <validate-jwt header-name="Authorization" require-scheme="Bearer">
          <openid-config url="https://login.microsoftonline.com/common/.well-known/openid-configuration" />
          <required-claims>
            <claim name="aud" match="any">
              <value>{{partner-api-audience}}</value>
            </claim>
          </required-claims>
        </validate-jwt>
        <!-- Add correlation ID for distributed tracing -->
        <set-header name="X-Correlation-Id" exists-action="skip">
          <value>@(context.RequestId)</value>
        </set-header>
      </inbound>
      <backend>
        <base />
      </backend>
      <outbound>
        <base />
        <!-- Remove internal headers -->
        <set-header name="X-Powered-By" exists-action="delete" />
        <set-header name="X-AspNet-Version" exists-action="delete" />
      </outbound>
      <on-error>
        <base />
        <!-- Log errors to Application Insights -->
        <trace source="error-handler" severity="error">
          <message>@(context.LastError.Message)</message>
        </trace>
      </on-error>
    </policies>
  XML
}

# -----------------------------------------------------------------------------
# Named Values (from Key Vault)
# -----------------------------------------------------------------------------

resource "azurerm_api_management_named_value" "partner_audience" {
  name                = "partner-api-audience"
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  display_name        = "partner-api-audience"
  value               = "api://partner-integration"
}

# -----------------------------------------------------------------------------
# Diagnostic Settings
# -----------------------------------------------------------------------------

resource "azurerm_api_management_diagnostic" "app_insights" {
  identifier               = "applicationinsights"
  api_management_name      = azurerm_api_management.main.name
  resource_group_name      = var.resource_group_name
  api_management_logger_id = azurerm_api_management_logger.app_insights.id

  sampling_percentage = 100

  always_log_errors = true
  log_client_ip     = true

  frontend_request {
    body_bytes = 1024
    headers_to_log = [
      "X-Correlation-Id",
      "Content-Type",
    ]
  }

  frontend_response {
    body_bytes = 1024
    headers_to_log = [
      "X-Correlation-Id",
    ]
  }

  backend_request {
    body_bytes = 1024
    headers_to_log = [
      "X-Correlation-Id",
    ]
  }

  backend_response {
    body_bytes = 1024
  }
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "apim_id" {
  value = azurerm_api_management.main.id
}

output "gateway_url" {
  value = azurerm_api_management.main.gateway_url
}

output "management_api_url" {
  value = azurerm_api_management.main.management_api_url
}

output "developer_portal_url" {
  value = azurerm_api_management.main.developer_portal_url
}
