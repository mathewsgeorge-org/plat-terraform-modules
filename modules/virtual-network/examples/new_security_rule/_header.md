# Example of associating Network Security Groups with Azure Virtual Network subnet

This code sample shows how to create and manage Azure Virtual Networks (vNets) and associate Netwrok Security Groups.

## Fork naming

This example uses the local shared naming API (`application_id = "example"`,
`environment = "dev"`), or the equivalent `naming_context` for standalone
submodules. Resource and delegation names are generated; service delegation
enums and references to existing resources are passed through unchanged.
An example-only random namespace isolates deployments. Region selection retains
the upstream filters and is additionally limited to approved naming regions.
Supporting types outside the shared naming catalogue use example-only labels.