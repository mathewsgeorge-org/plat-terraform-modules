mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_id          = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
      subscription_resource_id = "/subscriptions/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
    }
  }
}

mock_provider "azapi" {
  alias = "other_subscription"
  mock_data "azapi_client_config" {
    defaults = {
      subscription_id          = "00000000-0000-0000-0000-000000000002"
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000002"
    }
  }
}

mock_provider "random" {}

override_resource {
  target = azapi_resource.this
  values = {
    id = "/subscriptions/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee/resourceGroups/mocked"
  }
}

variables {
  application_id   = "platform"
  environment      = "test"
  location         = "uksouth"
  enable_telemetry = false
  lock             = { kind = "CanNotDelete" }
}

run "generated_group_and_lock" {
  command = plan

  assert {
    condition = (
      can(regex("^rg-platform-test-uks-001-[0-9a-f]{8}$", azapi_resource.this[0].name)) &&
      azapi_resource.this[0].name == output.generated_names.resource_group &&
      azapi_resource.this[0].parent_id == "/subscriptions/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee" &&
      can(regex("^lock-platform-test-uks-001-[0-9a-f]{8}$", azapi_resource.lock[0].name)) &&
      azapi_resource.lock[0].name == output.generated_names.lock &&
      azapi_resource.lock[0].body.properties.level == "CanNotDelete" &&
      output.name == output.generated_names.resource_group
    )
    error_message = "The group and optional lock must receive subscription-scoped platform names without changing lock kind or the original name output."
  }
}

run "stable_names" {
  command = plan

  assert {
    condition     = output.generated_names == run.generated_group_and_lock.generated_names
    error_message = "Repeated requests must resolve to the same group and lock names."
  }
}

run "lock_override_preserves_generated_group_name" {
  command = apply

  variables {
    lock = { kind = "ReadOnly", name = "Existing_Lock-(1)" }
  }

  assert {
    condition = (
      azapi_resource.this[0].name == run.generated_group_and_lock.generated_names.resource_group &&
      azapi_resource.lock[0].name == "Existing_Lock-(1)" &&
      output.generated_names.resource_group == output.name &&
      output.generated_names.lock == "Existing_Lock-(1)" &&
      output.resource_id == azapi_resource.this[0].id &&
      output.location == var.location
    )
    error_message = "An explicit lock name must not change the generated group name or original output values."
  }
}

run "different_instance_regenerates_group_and_lock" {
  command = plan

  variables {
    instance = "002"
  }

  assert {
    condition = (
      can(regex("^rg-platform-test-uks-002-[0-9a-f]{8}$", output.generated_names.resource_group)) &&
      output.generated_names.resource_group != run.generated_group_and_lock.generated_names.resource_group &&
      output.generated_names.lock != run.generated_group_and_lock.generated_names.lock
    )
    error_message = "A different instance must regenerate both the group and its lock name."
  }
}

run "no_optional_lock" {
  command = plan

  variables {
    lock = null
  }

  assert {
    condition     = length(azapi_resource.lock) == 0 && keys(output.generated_names) == ["resource_group"]
    error_message = "Naming must not create an unrequested lock or expose a phantom lock name."
  }
}

run "ignore_tag_changes_uses_same_names" {
  command = plan

  variables {
    ignore_tag_changes = true
  }

  assert {
    condition = (
      length(azapi_resource.this) == 0 &&
      length(azapi_resource.this_ignore_tag_changes) == 1 &&
      azapi_resource.this_ignore_tag_changes[0].name == run.generated_group_and_lock.generated_names.resource_group &&
      output.generated_names == run.generated_group_and_lock.generated_names
    )
    error_message = "Both upstream tag-management branches must use identical naming without changing their resource addresses."
  }
}

run "different_provider_subscription" {
  command = plan

  providers = {
    azapi  = azapi.other_subscription
    random = random
  }

  assert {
    condition = (
      azapi_resource.this[0].parent_id == "/subscriptions/00000000-0000-0000-0000-000000000002" &&
      output.generated_names.resource_group != run.generated_group_and_lock.generated_names.resource_group &&
      output.generated_names.lock != run.generated_group_and_lock.generated_names.lock
    )
    error_message = "Names must derive from the configured provider subscription, not a parent resource group or caller environment."
  }
}

run "subscription_case_is_normalized" {
  command = plan

  override_data {
    target = data.azapi_client_config.current
    values = {
      subscription_id = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    }
  }

  assert {
    condition     = output.generated_names == run.generated_group_and_lock.generated_names
    error_message = "Subscription casing must not change generated group or lock names."
  }
}
