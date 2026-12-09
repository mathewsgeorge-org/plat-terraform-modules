variables {
  enable_telemetry = false
  location         = "uksouth"
}

run "resource_group_smoke" {
  command = apply

  module {
    source = "./examples/default"
  }

  assert {
    condition = (
      can(regex("^rg-example-dev-uks-001-[0-9a-f]{8}$", output.name)) &&
      can(regex("^/subscriptions/[0-9a-fA-F-]+/resourceGroups/${output.name}$", output.resource_id)) &&
      output.resource.location == "uksouth" &&
      output.resource.generated_names.resource_group == output.name
    )
    error_message = "The isolated default example must deploy in uksouth with a generated name and consistent live resource outputs."
  }
}
