# Simple example for the Azure Virtual Network module

This shows how to create and manage Azure Virtual Networks (vNets) using the minimal, default values from the module.

## Fork naming

This example uses the local shared naming API (`application_id = "example"`,
`environment = "dev"`), or the equivalent `naming_context` for standalone
submodules. Resource and delegation names are generated; service delegation
enums and references to existing resources are passed through unchanged.
An example-only random namespace isolates deployments. Resources default to
`uksouth` for testing; override `location` to use another approved naming region.
Supporting types outside the shared naming catalogue use example-only labels.