# Copyright (c) Microsoft Corporation.
# Licensed under the MIT license.

resource "azurerm_kubernetes_cluster" "brain" {
  name                              = "aks-${var.prefix}-brain"
  location                          = var.location
  resource_group_name               = azurerm_resource_group.workload.name
  dns_prefix                        = "${var.prefix}-brain"
  sku_tier                          = var.aks_sku_tier
  local_account_disabled            = true
  role_based_access_control_enabled = true
  oidc_issuer_enabled               = true
  workload_identity_enabled         = true
  run_command_enabled               = false
  automatic_upgrade_channel         = "patch"
  node_os_upgrade_channel           = "NodeImage"
  tags                              = local.tags

  # AKS selects a currently recommended GA Kubernetes version at creation.
  # AzureLinux maps to the supported Azure Linux image for that version.
  # These are ordinary OCI nodes, not Kata/virtual nodes or a sandbox runtime.
  default_node_pool {
    name                        = "system"
    temporary_name_for_rotation = "sysrotate"
    vm_size                     = var.node_vm_size
    node_count                  = var.node_count
    os_sku                      = "AzureLinux"
    workload_runtime            = "OCIContainer"
    node_public_ip_enabled      = false
    os_disk_type                = "Managed"
    tags                        = local.tags

    upgrade_settings {
      max_surge = "1"
    }
  }

  # Platform control-plane and kubelet identities are separate from the single
  # application UAMI. Neither is assigned OpenAI or SandboxGroup access.
  identity {
    type = "SystemAssigned"
  }

  # Empty ranges deliberately omit IP restrictions, not authentication/RBAC.
  dynamic "api_server_access_profile" {
    for_each = length(var.authorized_ip_ranges) > 0 ? [true] : []
    content {
      authorized_ip_ranges = var.authorized_ip_ranges
    }
  }

  azure_active_directory_role_based_access_control {
    tenant_id              = azurerm_user_assigned_identity.brain.tenant_id
    admin_group_object_ids = var.admin_group_object_ids
    azure_rbac_enabled     = true
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"

    dynamic "advanced_networking" {
      for_each = var.enable_acns ? [true] : []
      content {
        observability_enabled = true
        security_enabled      = true
      }
    }
  }

  # LIMITATION: Standard LB provides node/infrastructure Internet egress; this
  # is NOT an all-node-egress lockdown or a network-isolated AKS cluster.
  # ACNS enables capabilities (and adds cost), but does not itself default-deny.
  # The application owns namespace/pod-specific default-deny + allow policies,
  # including DNS, Entra token exchange, existing OpenAI, Sandbox data plane,
  # and trusted GitHub publisher destinations. Keep AKS infrastructure egress
  # separate from those policies. AKS manages its own node VNet/subnet here.
  timeouts {
    create = "90m"
    update = "90m"
    delete = "90m"
  }
}

resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                            = azurerm_container_registry.brain.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.brain.kubelet_identity[0].object_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

# azure_rbac_enabled = true makes Azure RBAC authorize kubectl requests. The
# admin principals therefore need a Kubernetes data-plane role at cluster scope.
resource "azurerm_role_assignment" "aks_cluster_admin" {
  for_each             = var.admin_group_object_ids
  scope                = azurerm_kubernetes_cluster.brain.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = each.value
}