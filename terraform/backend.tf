# -----------------------------------------------------------------------------
# Remote State Configuration
#
# State is stored in Azure Storage Account.
# Backend config values are provided via backend.hcl files per environment.
#
# Example backend.hcl:
#   resource_group_name  = "rg-terraform-state"
#   storage_account_name = "stterraformstate"
#   container_name       = "tfstate"
#   key                  = "intplatform-dev.tfstate"
#
# Init with: terraform init -backend-config=environments/dev/backend.hcl
# -----------------------------------------------------------------------------

terraform {
  backend "azurerm" {}
}
