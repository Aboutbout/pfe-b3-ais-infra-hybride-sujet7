terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {}

variable "enable_vpn_gateway" {
  description = "Passer a true uniquement pendant les seances de test IPsec"
  type        = bool
  default     = false
}

variable "key_vault_name" {
  description = "Nom unique mondialement (3-24 car., lettres/chiffres/tirets)"
  type        = string
  default     = "kv-pfe-secrets-ece7"
}

# 1. Groupe de ressources (RGPD : France Central)
resource "azurerm_resource_group" "pfe" {
  name     = "rg-pfe-hybride-sujet7"
  location = "belgiumcentral"
}

# 2. Réseau virtuel et sous-réseaux
resource "azurerm_virtual_network" "cloud" {
  name                = "vnet-cloud-pfe"
  address_space       = ["10.10.0.0/16"]
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name
}

resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.pfe.name
  virtual_network_name = azurerm_virtual_network.cloud.name
  address_prefixes     = ["10.10.0.0/27"]
}

resource "azurerm_subnet" "public" {
  name                 = "snet-public"
  resource_group_name  = azurerm_resource_group.pfe.name
  virtual_network_name = azurerm_virtual_network.cloud.name
  address_prefixes     = ["10.10.1.0/24"]
}

resource "azurerm_subnet" "private" {
  name                 = "snet-prive"
  resource_group_name  = azurerm_resource_group.pfe.name
  virtual_network_name = azurerm_virtual_network.cloud.name
  address_prefixes     = ["10.10.2.0/24"]
}

# 3. NSG Public : uniquement HTTP (certbot/redirection) et HTTPS entrants
resource "azurerm_network_security_group" "nsg_public" {
  name                = "nsg-snet-public"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name

  security_rule {
    name                       = "Allow-HTTP-HTTPS-Inbound"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "10.10.1.0/24"
  }
}

resource "azurerm_subnet_network_security_group_association" "public" {
  subnet_id                 = azurerm_subnet.public.id
  network_security_group_id = azurerm_network_security_group.nsg_public.id
}

# 4. NSG Privé : seul snet-public (Reverse Proxy) peut joindre GLPI
resource "azurerm_network_security_group" "nsg_prive" {
  name                = "nsg-snet-prive"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name

  security_rule {
    name                       = "Allow-Web-From-Public-Subnet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "10.10.1.0/24"
    destination_address_prefix = "10.10.2.0/24"
  }
}

resource "azurerm_subnet_network_security_group_association" "prive" {
  subnet_id                 = azurerm_subnet.private.id
  network_security_group_id = azurerm_network_security_group.nsg_prive.id
}

# 5. Azure Key Vault (coffre-fort de secrets)
resource "azurerm_key_vault" "secrets" {
  name                       = var.key_vault_name
  location                   = azurerm_resource_group.pfe.location
  resource_group_name        = azurerm_resource_group.pfe.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false

  access_policy {
    tenant_id = data.azurerm_client_config.current.tenant_id
    object_id = data.azurerm_client_config.current.object_id

    secret_permissions = ["Get", "List", "Set", "Delete", "Purge"]
  }
}

# 6. VPN Gateway (éteinte par défaut : coût 0 $ tant que enable_vpn_gateway = false)
resource "azurerm_public_ip" "vgw_pip" {
  count               = var.enable_vpn_gateway ? 1 : 0
  name                = "pip-cld-vgw-01"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_virtual_network_gateway" "vgw" {
  count               = var.enable_vpn_gateway ? 1 : 0
  name                = "CLD-VGW-01"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = "Basic"
  generation          = "Generation1"

  ip_configuration {
    name                          = "vnetGatewayConfig"
    public_ip_address_id          = azurerm_public_ip.vgw_pip[0].id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
}