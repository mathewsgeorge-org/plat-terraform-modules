mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "random" {}

variables {
  application_id   = "network"
  environment      = "test"
  location         = "westeurope"
  parent_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming"
  address_space    = ["10.0.0.0/16"]
  enable_telemetry = false
}

override_resource {
  target = azapi_resource.vnet
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/mocked"
  }
}

run "generated_children_and_passthrough" {
  command = apply

  variables {
    subnets = {
      app = {
        address_prefixes = ["10.0.1.0/24"]
        delegations = [{
          service_delegation = { name = "Microsoft.Web/serverFarms" }
        }]
        network_security_group = {
          id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/networkSecurityGroups/existing"
        }
      }
      private = {
        address_prefixes = ["10.0.2.0/24"]
      }
    }
    peerings = {
      hub = {
        remote_virtual_network_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/hub"
        create_reverse_peering             = true
        allow_forwarded_traffic            = true
      }
    }
    diagnostic_settings = {
      first = {
        workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs"
      }
      second = {
        workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs"
      }
    }
    lock = { kind = "CanNotDelete" }
  }

  assert {
    condition = (
      can(regex("^vnet-network-test-weu-001-[0-9a-f]{8}$", azapi_resource.vnet.name)) &&
      module.subnet["app"].name == output.generated_names["subnet/app"] &&
      module.subnet["private"].name == output.generated_names["subnet/private"] &&
      module.subnet["app"].name != module.subnet["private"].name &&
      module.peering["hub"].name == output.generated_names["peering/hub"] &&
      module.peering["hub"].reverse_name == output.generated_names["reverse_peering/hub"] &&
      module.peering["hub"].name != module.peering["hub"].reverse_name &&
      azapi_resource.lock[0].name == output.generated_names["lock"] &&
      azapi_resource.diagnostic_settings["first"].name == output.generated_names["diagnostic/first"] &&
      azapi_resource.diagnostic_settings["first"].name != azapi_resource.diagnostic_settings["second"].name
    )
    error_message = "The root and every configurable child must receive distinct policy-generated names."
  }
  assert {
    condition = (
      module.subnet["app"].resource.body.properties.delegations[0].name == output.generated_names["delegation/app/0"] &&
      module.subnet["app"].resource.body.properties.delegations[0].properties.serviceName == "Microsoft.Web/serverFarms" &&
      module.subnet["app"].resource.body.properties.networkSecurityGroup.id == var.subnets["app"].network_security_group.id &&
      module.subnet["app"].resource.body.properties.addressPrefixes == var.subnets["app"].address_prefixes &&
      azapi_resource.vnet.body.properties.addressSpace.addressPrefixes == var.address_space
    )
    error_message = "Naming must not change service delegation enums, existing resource IDs, or addressing."
  }
}

run "explicit_overrides_and_independent_delegation_scopes" {
  command = apply

  variables {
    name = "existing-vnet"
    subnets = {
      gateway = {
        name             = "GatewaySubnet"
        address_prefixes = ["10.0.3.0/24"]
      }
      one = {
        name             = "existing-one"
        address_prefixes = ["10.0.1.0/24"]
        delegations = [{
          name               = "shared-label"
          service_delegation = { name = "Microsoft.Web/serverFarms" }
        }]
      }
      two = {
        name             = "existing-two"
        address_prefixes = ["10.0.2.0/24"]
        delegations = [{
          name               = "shared-label"
          service_delegation = { name = "Microsoft.Web/serverFarms" }
        }]
      }
    }
    peerings = {
      hub = {
        name                               = "existing-forward"
        reverse_name                       = "existing-reverse"
        remote_virtual_network_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/hub"
        create_reverse_peering             = true
      }
    }
    diagnostic_settings = {
      existing = {
        name                  = "existing-diagnostic"
        workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs"
      }
    }
    lock = { kind = "ReadOnly", name = "existing-lock" }
  }

  assert {
    condition = (
      azapi_resource.vnet.name == "existing-vnet" &&
      module.subnet["gateway"].name == "GatewaySubnet" &&
      module.subnet["one"].resource.body.properties.delegations[0].name == "shared-label" &&
      module.subnet["two"].resource.body.properties.delegations[0].name == "shared-label" &&
      module.peering["hub"].name == "existing-forward" &&
      module.peering["hub"].reverse_name == "existing-reverse" &&
      azapi_resource.diagnostic_settings["existing"].name == "existing-diagnostic" &&
      azapi_resource.lock[0].name == "existing-lock"
    )
    error_message = "Explicit names, including reserved subnets and labels reused under distinct parents, must be preserved."
  }
}

run "standalone_subnet_generated" {
  command = apply

  module {
    source = "./modules/subnet"
  }

  variables {
    parent_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/existing"
    address_prefixes = ["10.1.0.0/24"]
    naming_context = {
      application_id = "network"
      environment    = "test"
      location       = "westeurope"
      key            = "app"
    }
    delegations = [{
      service_delegation = { name = "Microsoft.Web/serverFarms" }
    }]
  }

  assert {
    condition = (
      can(regex("^snet-network-test-weu-001-app-[0-9a-f]{8}$", output.name)) &&
      can(regex("^dlg-", output.resource.body.properties.delegations[0].name)) &&
      output.resource.body.properties.delegations[0].properties.serviceName == "Microsoft.Web/serverFarms"
    )
    error_message = "Standalone subnet naming context must generate the subnet and delegation label, not the service enum."
  }
}

run "standalone_subnet_explicit_compatibility" {
  command = apply

  module {
    source = "./modules/subnet"
  }

  variables {
    name             = "GatewaySubnet"
    parent_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/existing"
    address_prefixes = ["10.1.0.0/24"]
  }

  assert {
    condition     = output.name == "GatewaySubnet"
    error_message = "Standalone explicit-name use must not require application or environment inputs."
  }
}

run "standalone_peering_generated" {
  command = apply

  module {
    source = "./modules/peering"
  }

  variables {
    parent_id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/existing"
    remote_virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/hub"
    create_reverse_peering    = true
    naming_context = {
      application_id = "network"
      environment    = "test"
      location       = "westeurope"
      key            = "hub"
    }
  }

  assert {
    condition = (
      can(regex("^peer-network-test-weu-001-hub-[0-9a-f]{8}$", output.name)) &&
      can(regex("^peer-network-test-weu-001-hub-[0-9a-f]{8}$", output.reverse_name)) &&
      output.name != output.reverse_name
    )
    error_message = "Standalone peering must name both directions using distinct source/destination scope."
  }
}

run "standalone_peering_explicit_compatibility" {
  command = apply

  module {
    source = "./modules/peering"
  }

  variables {
    name                      = "existing-forward"
    reverse_name              = "existing-reverse"
    parent_id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/existing"
    remote_virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/hub"
    create_reverse_peering    = true
  }

  assert {
    condition     = output.name == "existing-forward" && output.reverse_name == "existing-reverse"
    error_message = "Standalone explicit peering names must remain usable without naming context."
  }
}

run "generated_ipam_subnet" {
  command = plan

  variables {
    subnets = {
      ipam = {
        ipam_pools = [{
          pool_id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/networkManagers/manager/ipamPools/pool"
          prefix_length = 24
        }]
        delegations = [{
          service_delegation = { name = "Microsoft.Web/serverFarms" }
        }]
      }
    }
  }

  assert {
    condition = (
      module.subnet["ipam"].name == output.generated_names["subnet/ipam"] &&
      module.subnet["ipam"].resource.body.properties.delegations[0].name == output.generated_names["delegation/ipam/0"] &&
      module.subnet["ipam"].resource.body.properties.ipamPoolPrefixAllocations[0].pool.id == var.subnets["ipam"].ipam_pools[0].pool_id
    )
    error_message = "The IPAM path must use the same generated naming API without changing pool IDs."
  }
}

run "reverse_peering_hash_includes_source" {
  command = apply

  module {
    source = "./modules/peering"
  }

  variables {
    parent_id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/another-source"
    remote_virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.Network/virtualNetworks/hub"
    create_reverse_peering    = true
    naming_context = {
      application_id = "network"
      environment    = "test"
      location       = "westeurope"
      key            = "hub"
    }
  }

  assert {
    condition     = output.reverse_name != run.standalone_peering_generated.reverse_name
    error_message = "Peerings from different sources into one destination must not reuse the reverse name."
  }
}
