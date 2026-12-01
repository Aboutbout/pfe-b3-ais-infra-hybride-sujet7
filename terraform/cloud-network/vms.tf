variable "vm_size_rp" {
  description = "Gabarit minimal Bv2 pour CLD-RP-01 (2 vCPU, 1 Go RAM)"
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "vm_size_glpi" {
  description = "Gabarit Bv2 pour CLD-GLPI-01 (2 vCPU, 4 Go RAM)"
  type        = string
  default     = "Standard_B2als_v2"
}

variable "rp_dns_label" {
  description = "Sous-domaine public gratuit Azure (unique dans la region)"
  type        = string
  default     = "pfe-sujet7-novatech-rp"
}

# ==============================================================================
# 1. CLD-RP-01 : Reverse Proxy dans snet-public (Zone 2, 10.10.1.10 + IP publique)
# ==============================================================================
resource "azurerm_public_ip" "rp_pip" {
  name                = "pip-cld-rp-01"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["2"]
  domain_name_label   = var.rp_dns_label
}

resource "azurerm_network_interface" "rp_nic" {
  name                = "nic-cld-rp-01"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.public.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.10.1.10"
    public_ip_address_id          = azurerm_public_ip.rp_pip.id
  }
}

resource "azurerm_linux_virtual_machine" "rp" {
  name                            = "CLD-RP-01"
  computer_name                   = "CLD-RP-01"
  resource_group_name             = azurerm_resource_group.pfe.name
  location                        = azurerm_resource_group.pfe.location
  zone                            = "2"
  size                            = var.vm_size_rp
  admin_username                  = "azureadmin"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.rp_nic.id]

  admin_ssh_key {
    username   = "azureadmin"
    public_key = file(pathexpand("~/.ssh/id_rsa_pfe.pub"))
  }

  os_disk {
    name                 = "osdisk-cld-rp-01"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

# ==============================================================================
# 2. CLD-GLPI-01 : Serveur GLPI dans snet-prive (Zone 2, 10.10.2.10, ZERO IP publique)
# ==============================================================================
resource "azurerm_network_interface" "glpi_nic" {
  name                = "nic-cld-glpi-01"
  location            = azurerm_resource_group.pfe.location
  resource_group_name = azurerm_resource_group.pfe.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.private.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.10.2.10"
  }
}

resource "azurerm_linux_virtual_machine" "glpi" {
  name                            = "CLD-GLPI-01"
  computer_name                   = "CLD-GLPI-01"
  resource_group_name             = azurerm_resource_group.pfe.name
  location                        = azurerm_resource_group.pfe.location
  zone                            = "2"
  size                            = var.vm_size_glpi
  admin_username                  = "azureadmin"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.glpi_nic.id]

  admin_ssh_key {
    username   = "azureadmin"
    public_key = file(pathexpand("~/.ssh/id_rsa_pfe.pub"))
  }

  os_disk {
    name                 = "osdisk-cld-glpi-01"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

# ==============================================================================
# 3. FinOps : Arrêt automatique quotidien à 22h00 (heure de Paris/Bruxelles)
# ==============================================================================

# ==============================================================================
# 4. Sorties utiles (IP publique et FQDN gratuit Let's Encrypt)
# ==============================================================================
output "cld_rp_01_public_ip" {
  value = azurerm_public_ip.rp_pip.ip_address
}

output "cld_rp_01_fqdn" {
  value = azurerm_public_ip.rp_pip.fqdn
}