# Copyright (c) Microsoft Corporation.
# Licensed under the MIT license.

variable "subscription_id" {
  type        = string
  description = "Subscription in which the scaffold resources would be created."

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be a UUID."
  }
}

variable "location" {
  type        = string
  description = "Azure region for AKS, ACR, the brain identity, and resource group metadata."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]+$", var.location))
    error_message = "Use an Azure region name such as eastus2."
  }
}

variable "sandbox_region" {
  type        = string
  description = "SandboxGroup region with Sandbox availability; independent of the AKS region."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]+$", var.sandbox_region))
    error_message = "Use an Azure region name with SandboxGroup service availability."
  }
}

variable "prefix" {
  type        = string
  description = "Short lowercase alphanumeric naming prefix, starting with a letter (3-12 characters)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.prefix))
    error_message = "prefix must contain 3-12 lowercase letters/numbers and start with a letter."
  }
}

variable "admin_group_object_ids" {
  type        = set(string)
  description = "Required existing Entra group object IDs granted AKS cluster administrator access."

  validation {
    condition = length(var.admin_group_object_ids) > 0 && alltrue([
      for id in var.admin_group_object_ids : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))
    ])
    error_message = "Provide at least one valid Entra admin group object UUID."
  }
}

variable "authorized_ip_ranges" {
  type        = set(string)
  description = "IPv4 CIDRs allowed to reach the authenticated public AKS API. An empty set disables IP restrictions (publicly reachable; Entra authentication and RBAC still required)."

  validation {
    condition = length(var.authorized_ip_ranges) <= 200 && alltrue([
      for cidr in var.authorized_ip_ranges : can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) >= 1, false)
    ])
    error_message = "Provide an empty set for unrestricted public API reachability, or 1-200 valid IPv4 CIDRs with prefix lengths 1-32."
  }
}

variable "create_foundry" {
  type        = bool
  default     = true
  description = "Create a Microsoft Foundry (AIServices) account with a model deployment in this deployment. When false, use the existing account given by openai_resource_id, openai_endpoint and openai_deployment."
}

variable "foundry_location" {
  type        = string
  default     = "eastus2"
  description = "Region of the Foundry account; it must offer the model with the GlobalStandard SKU."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]+$", var.foundry_location))
    error_message = "Use an Azure region name such as eastus2."
  }
}

variable "foundry_deployment_name" {
  type        = string
  default     = "gpt-6-luna"
  description = "Name of the model deployment to create; the brain addresses the model by this name."

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", var.foundry_deployment_name))
    error_message = "Provide a deployment name of 1-64 letters, numbers, underscores, periods, or hyphens, starting with alphanumeric."
  }
}

variable "foundry_model_name" {
  type        = string
  default     = "gpt-6-luna"
  description = "OpenAI model to deploy."
}

variable "foundry_model_version" {
  type        = string
  default     = "2026-03-05"
  description = "Model version to deploy."
}

variable "foundry_capacity" {
  type        = number
  default     = 100
  description = "GlobalStandard capacity in thousands of tokens per minute. Must fit within your subscription quota for the model."

  validation {
    condition     = var.foundry_capacity >= 1 && floor(var.foundry_capacity) == var.foundry_capacity
    error_message = "foundry_capacity must be a positive integer."
  }
}

variable "openai_resource_id" {
  type        = string
  default     = ""
  description = "Only used when create_foundry is false: existing Foundry / Azure OpenAI account ARM ID. May be in another subscription in the same tenant."

  validation {
    condition     = var.openai_resource_id == "" || can(regex("(?i)^/subscriptions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/resourceGroups/[^/]+/providers/Microsoft\\.CognitiveServices/accounts/[^/]+$", var.openai_resource_id))
    error_message = "Provide a complete existing Microsoft.CognitiveServices/accounts resource ID."
  }
}

variable "openai_endpoint" {
  type        = string
  default     = ""
  description = "Only used when create_foundry is false: existing Microsoft Foundry / Azure OpenAI HTTPS endpoint the brain calls (Entra auth via workload identity)."

  validation {
    condition     = var.openai_endpoint == "" || can(regex("^https://[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.(openai|services\\.ai|cognitiveservices)\\.azure\\.com(/openai)?/?$", var.openai_endpoint))
    error_message = "Use https://<resource>.services.ai.azure.com or https://<resource>.openai.azure.com, with an optional /openai path and no query, credentials, or port."
  }
}

variable "openai_deployment" {
  type        = string
  default     = ""
  description = "Only used when create_foundry is false: name of an existing model deployment on the supplied Foundry resource."

  validation {
    condition     = var.openai_deployment == "" || can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", var.openai_deployment))
    error_message = "Provide a deployment name of 1-64 letters, numbers, underscores, periods, or hyphens, starting with alphanumeric."
  }
}

variable "node_count" {
  type        = number
  description = "Fixed normal-node count for the initial test; not a production availability topology."
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 10 && floor(var.node_count) == var.node_count
    error_message = "node_count must be an integer between 1 and 10."
  }
}

variable "node_vm_size" {
  type        = string
  description = "AKS system-pool VM size available in the chosen region; use at least 2 vCPU and 4 GiB RAM."
  default     = "Standard_D2s_v5"
}

variable "aks_sku_tier" {
  type        = string
  description = "AKS cluster pricing tier: 'Free' (no cluster management fee, ideal for dev/test) or 'Standard' (includes financially backed uptime SLA)."
  default     = "Free"

  validation {
    condition     = contains(["Free", "Standard", "Premium"], var.aks_sku_tier)
    error_message = "aks_sku_tier must be Free, Standard, or Premium."
  }
}

variable "enable_acns" {
  type        = bool
  description = "Enable Advanced Container Networking Services (ACNS). When false (default), avoids the per-node-hour ACNS fee."
  default     = false
}

variable "tags" {
  type        = map(string)
  description = "Additional non-secret resource tags."
  default     = {}
}