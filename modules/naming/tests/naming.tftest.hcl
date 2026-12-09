variables {
  application_id   = "pay01"
  environment      = "dev"
  location         = "westeurope"
  uniqueness_scope = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/pay-dev"
  resources = {
    vnet = { resource_type = "virtual_network" }
    st   = { resource_type = "storage_account" }
    app  = { resource_type = "subnet", key = "app" }
  }
}

run "generated_names" {
  command = plan

  assert {
    condition     = output.names.vnet == "vnet-pay01-dev-weu-001-4c2f10f7" && output.names.app == "snet-pay01-dev-weu-001-app-b3719f78"
    error_message = "The versioned naming convention must produce the exact approved fixture names."
  }
  assert {
    condition     = length(output.names.st) == 24 && can(regex("^st[a-z0-9]{22}$", output.names.st))
    error_message = "Storage account must use its compact 24-character format."
  }
  assert {
    condition     = output.names.st == "stpay01devweb882247a4c43"
    error_message = "Storage account formatting and its 12-character hash must remain stable."
  }
}

run "stable_names" {
  command = plan
  assert {
    condition     = output.names == run.generated_names.names
    error_message = "Repeated naming requests must be deterministic."
  }
}

run "different_scope" {
  command = plan
  variables {
    uniqueness_scope = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/pay-dev"
  }
  assert {
    condition     = output.names.st != run.generated_names.names.st
    error_message = "Global names must differ across deployment scopes."
  }
}

run "different_instance" {
  command = plan
  variables {
    instance = "002"
  }
  assert {
    condition     = output.names.vnet != run.generated_names.names.vnet && output.names.st != run.generated_names.names.st
    error_message = "Distinct instances must receive distinct names."
  }
}

run "different_namespace" {
  command = plan
  variables {
    naming_namespace = "vodafone"
  }
  assert {
    condition     = output.names.st != run.generated_names.names.st
    error_message = "A namespace must disambiguate global names."
  }
}

run "normalization_and_truncation" {
  command = plan
  variables {
    application_id = "abcdefghijklmnopqrstuvwxyz123456"
    resources = {
      first  = { resource_type = "container", key = "a_very_long_key_which_will_be_truncated_because_it_is_longer_than_the_allowed_name" }
      second = { resource_type = "container", key = "a-very-long-key-which-will-be-truncated-because-it-is-longer-than-the-allowed-name" }
      table  = { resource_type = "table", key = "audit-trail" }
      user   = { resource_type = "local_user", key = "sftp-user" }
    }
  }
  assert {
    condition     = length(output.names.first) <= 63 && length(output.names.second) <= 63 && output.names.first != output.names.second
    error_message = "Truncation and normalization must retain the distinguishing hash."
  }
  assert {
    condition     = can(regex("^[a-z][a-z0-9]{2,62}$", output.names.table)) && can(regex("^[a-z0-9]{3,64}$", output.names.user))
    error_message = "Tables and local users must not contain hyphens."
  }
}

run "explicit_and_reserved_names" {
  command = plan
  variables {
    resources = {
      gateway = { resource_type = "subnet", name = "GatewaySubnet" }
      bastion = { resource_type = "subnet", name = "AzureBastionSubnet" }
      legacy  = { resource_type = "virtual_network", name = "Existing_VNet" }
      website = { resource_type = "container", name = "$web" }
    }
  }
  assert {
    condition     = output.names.gateway == "GatewaySubnet" && output.names.bastion == "AzureBastionSubnet" && output.names.legacy == "Existing_VNet" && output.names.website == "$web"
    error_message = "Explicit names must be preserved exactly."
  }
}

run "duplicate_names_rejected" {
  command = plan
  variables {
    resources = {
      first  = { resource_type = "container", parent = "account", name = "same" }
      second = { resource_type = "filesystem", parent = "account", name = "same" }
    }
  }
  expect_failures = [output.names]
}

run "different_parent_scopes" {
  command = plan
  variables {
    resources = {
      first  = { resource_type = "container", parent = "account-one", name = "same" }
      second = { resource_type = "container", parent = "account-two", name = "same" }
    }
  }
  assert {
    condition     = output.names.first == output.names.second
    error_message = "The same explicit name is permitted under different parents."
  }
}

run "invalid_storage_name" {
  command = plan
  variables {
    resources = { st = { resource_type = "storage_account", name = "Invalid-Storage" } }
  }
  expect_failures = [output.names]
}

run "invalid_lengths_and_characters" {
  command = plan
  variables {
    resources = {
      short = { resource_type = "container", name = "ab" }
      long  = { resource_type = "subnet", name = "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabc" }
      queue = { resource_type = "queue", name = "bad--queue" }
      table = { resource_type = "table", name = "Tables" }
      end   = { resource_type = "virtual_network", name = "bad." }
    }
  }
  expect_failures = [output.names]
}

run "invalid_environment" {
  command = plan
  variables {
    environment = "production"
  }
  expect_failures = [var.environment]
}

run "unsupported_region" {
  command = plan
  variables {
    location = "moonbase"
  }
  expect_failures = [var.location]
}

run "invalid_application" {
  command = plan
  variables {
    application_id = "!!!"
  }
  expect_failures = [var.application_id]
}

run "unsupported_resource" {
  command = plan
  variables {
    resources = { invalid = { resource_type = "not-a-resource" } }
  }
  expect_failures = [var.resources]
}

run "all_resource_types" {
  command = plan
  variables {
    resources = {
      group      = { resource_type = "resource_group" }
      vnet       = { resource_type = "virtual_network" }
      subnet     = { resource_type = "subnet" }
      peer       = { resource_type = "peering" }
      delegation = { resource_type = "delegation" }
      storage    = { resource_type = "storage_account" }
      container  = { resource_type = "container", key = "data" }
      queue      = { resource_type = "queue" }
      table      = { resource_type = "table" }
      share      = { resource_type = "share" }
      filesystem = { resource_type = "filesystem", key = "lake" }
      user       = { resource_type = "local_user" }
      endpoint   = { resource_type = "private_endpoint" }
      nic        = { resource_type = "network_interface" }
      connection = { resource_type = "service_connection" }
      dns        = { resource_type = "dns_zone_group" }
      ip         = { resource_type = "ip_configuration" }
      diagnostic = { resource_type = "diagnostic_setting" }
      lock       = { resource_type = "lock" }
    }
  }
  assert {
    condition     = length(output.names) == 19 && alltrue([for name in values(output.names) : length(name) > 0])
    error_message = "Every supported resource type must generate a valid effective name."
  }
}

run "invalid_scope" {
  command = plan
  variables {
    uniqueness_scope = " "
  }
  expect_failures = [var.uniqueness_scope]
}

run "invalid_instance" {
  command = plan
  variables {
    instance = "invalid/instance"
  }
  expect_failures = [var.instance]
}

run "maximum_lengths_accepted" {
  command = plan
  variables {
    resources = {
      group     = { resource_type = "resource_group", name = join("", [for i in range(90) : "a"]) }
      vnet      = { resource_type = "virtual_network", name = join("", [for i in range(64) : "a"]) }
      subnet    = { resource_type = "subnet", name = join("", [for i in range(80) : "a"]) }
      storage   = { resource_type = "storage_account", name = join("", [for i in range(24) : "a"]) }
      container = { resource_type = "container", name = join("", [for i in range(63) : "a"]) }
      table     = { resource_type = "table", name = join("", [for i in range(63) : "a"]) }
      user      = { resource_type = "local_user", name = join("", [for i in range(64) : "a"]) }
      endpoint  = { resource_type = "private_endpoint", name = join("", [for i in range(64) : "a"]) }
      lock      = { resource_type = "lock", name = join("", [for i in range(90) : "a"]) }
      diag      = { resource_type = "diagnostic_setting", name = join("", [for i in range(260) : "a"]) }
    }
  }
  assert {
    condition     = length(output.names.group) == 90 && length(output.names.storage) == 24 && length(output.names.subnet) == 80 && length(output.names.diag) == 260
    error_message = "Azure's inclusive upper length limits must be accepted."
  }

  run "resource_group_overrides" {
    command = plan
    variables {
      uniqueness_scope = "/subscriptions/00000000-0000-0000-0000-000000000001"
      resources = {
        generated = { resource_type = "resource_group" }
        shortest  = { resource_type = "resource_group", name = "a" }
        legacy    = { resource_type = "resource_group", name = "Existing_Group.(1)" }
      }
    }
    assert {
      condition = (
        can(regex("^rg-pay01-dev-weu-001-[0-9a-f]{8}$", output.names.generated)) &&
        output.names.shortest == "a" &&
        output.names.legacy == "Existing_Group.(1)"
      )
      error_message = "Resource groups must use the rg prefix and preserve valid overrides, including one-character names."
    }
  }

  run "resource_group_too_long" {
    command = plan
    variables {
      resources = { group = { resource_type = "resource_group", name = join("", [for i in range(91) : "a"]) } }
    }
    expect_failures = [output.names]
  }

  run "resource_group_trailing_period" {
    command = plan
    variables {
      resources = { group = { resource_type = "resource_group", name = "existing." } }
    }
    expect_failures = [output.names]
  }

  run "resource_group_invalid_characters" {
    command = plan
    variables {
      resources = { group = { resource_type = "resource_group", name = "invalid/group" } }
    }
    expect_failures = [output.names]
  }

  run "resource_group_empty_name" {
    command = plan
    variables {
      resources = { group = { resource_type = "resource_group", name = "" } }
    }
    expect_failures = [output.names]
  }
}
