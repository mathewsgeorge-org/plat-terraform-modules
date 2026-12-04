# Peer only specified address spaces example for Azure Virtual Network module

This sample shows how to create peerings only for specific address spaces in a virtual network.

## Fork naming

This example uses the local shared naming API (`application_id = "example"`,
`environment = "dev"`), or the equivalent `naming_context` for standalone
submodules. Resource and delegation names are generated; service delegation
enums and references to existing resources are passed through unchanged.
An example-only random namespace isolates deployments. Region selection retains
the upstream filters and is additionally limited to approved naming regions.
Supporting types outside the shared naming catalogue use example-only labels.