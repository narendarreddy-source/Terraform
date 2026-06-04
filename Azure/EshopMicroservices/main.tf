variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

data "azurerm_resource_group" "rg" {
  name = var.resource_group_name
}

# -------------------------
# Azure Container Registry
# -------------------------
resource "azurerm_container_registry" "acr" {
  name                = "eshopregistry2026"
  resource_group_name = data.azurerm_resource_group.rg.name
  location            = data.azurerm_resource_group.rg.location
  sku                 = "Basic"
  admin_enabled       = true
}

# -------------------------
# SQL Server
# -------------------------
resource "azurerm_mssql_server" "sql_server" {
  name                         = "eshop-logical-sqlserver"
  resource_group_name          = data.azurerm_resource_group.rg.name
  location                     = data.azurerm_resource_group.rg.location
  version                      = "12.0"
  administrator_login          = "sqladmin"
  administrator_login_password = "SecurePassword2026!"
}

# -------------------------
# SQL Databases
# -------------------------
resource "azurerm_mssql_database" "databases" {
  for_each = toset(["orders", "catalog"])

  name        = each.value
  server_id   = azurerm_mssql_server.sql_server.id
  collation   = "SQL_Latin1_General_CP1_CI_AS"
  sku_name    = "Basic"
  max_size_gb = 2
}

# ---------------------------------------------------------
# Azure Managed Redis (REQUIRES default_database)
# ---------------------------------------------------------
resource "azurerm_managed_redis" "redis" {
  name                = "eshop-managed-redis"
  location            = data.azurerm_resource_group.rg.location
  resource_group_name = data.azurerm_resource_group.rg.name

  sku_name = "Balanced_B0"

  # REQUIRED BLOCK
  default_database {
    client_protocol = "Encrypted"
  }
}

# -------------------------
# Container Apps Environment
# -------------------------
resource "azurerm_container_app_environment" "app_env" {
  name                = "eshop-containerapps-env"
  location            = data.azurerm_resource_group.rg.location
  resource_group_name = data.azurerm_resource_group.rg.name
}

# -------------------------
# Container Apps
# -------------------------
resource "azurerm_container_app" "apps" {
  for_each = toset(["orderservice", "cartservice", "catalogservice"])

  name                         = each.value
  resource_group_name          = data.azurerm_resource_group.rg.name
  container_app_environment_id = azurerm_container_app_environment.app_env.id
  revision_mode                = "Single"

  template {
    container {
      name   = "${each.value}-container"
      image  = "${azurerm_container_registry.acr.login_server}/${each.value}:latest"
      cpu    = 0.25
      memory = "0.5Gi"
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8080

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  registry {
    server               = azurerm_container_registry.acr.login_server
    username             = azurerm_container_registry.acr.admin_username
    password_secret_name = "acr-password"
  }

  secret {
    name  = "acr-password"
    value = azurerm_container_registry.acr.admin_password
  }
}







