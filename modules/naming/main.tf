locals {
  regions = {
    westeurope  = "weu"
    northeurope = "neu"
    uksouth     = "uks"
    ukwest      = "ukw"
    eastus      = "eus"
    eastus2     = "eu2"
    westus2     = "wu2"
    westus3     = "wu3"
  }

  # Rules are kept separate from formatting so explicit overrides are validated too.
  rules = {
    resource_group     = { prefix = "rg", min = 1, max = 90, compact = false, pattern = "^[a-zA-Z0-9_().-]{0,89}[a-zA-Z0-9_()-]$" }
    virtual_network    = { prefix = "vnet", min = 2, max = 64, compact = false, pattern = "^[a-zA-Z0-9][a-zA-Z0-9_.-]*[a-zA-Z0-9_]$" }
    subnet             = { prefix = "snet", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    peering            = { prefix = "peer", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    delegation         = { prefix = "dlg", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    storage_account    = { prefix = "st", min = 3, max = 24, compact = true, pattern = "^[a-z0-9]+$" }
    container          = { prefix = "cnt", min = 3, max = 63, compact = false, pattern = "^([a-z0-9]+(-[a-z0-9]+)*|\\$(root|web|logs))$" }
    queue              = { prefix = "que", min = 3, max = 63, compact = false, pattern = "^[a-z0-9]+(-[a-z0-9]+)*$" }
    table              = { prefix = "tbl", min = 3, max = 63, compact = true, pattern = "^[a-zA-Z][a-zA-Z0-9]*$" }
    share              = { prefix = "share", min = 3, max = 63, compact = false, pattern = "^[a-z0-9]+(-[a-z0-9]+)*$" }
    filesystem         = { prefix = "fs", min = 3, max = 63, compact = false, pattern = "^[a-z0-9]+(-[a-z0-9]+)*$" }
    local_user         = { prefix = "usr", min = 3, max = 64, compact = true, pattern = "^[a-z0-9]+$" }
    private_endpoint   = { prefix = "pe", min = 2, max = 64, compact = false, pattern = "^[a-zA-Z0-9][a-zA-Z0-9_.-]*[a-zA-Z0-9_]$" }
    network_interface  = { prefix = "nic", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    service_connection = { prefix = "psc", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    dns_zone_group     = { prefix = "pdzg", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    ip_configuration   = { prefix = "ipcfg", min = 1, max = 80, compact = false, pattern = "^[a-zA-Z0-9]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$" }
    diagnostic_setting = { prefix = "diag", min = 1, max = 260, compact = false, pattern = "^[^<>*%&:\\\\/?+\\x00-\\x1f]+$" }
    lock               = { prefix = "lock", min = 1, max = 90, compact = false, pattern = "^[a-zA-Z0-9_.()-]*[a-zA-Z0-9_()-]$" }
  }

  requests = {
    for id, resource in var.resources : id => merge(resource, {
      rule = local.rules[resource.resource_type]
    }) if contains(keys(local.rules), resource.resource_type)
  }
  region = lookup(local.regions, var.location, "")
  tokens = {
    for id, resource in local.requests : id => compact([
      resource.rule.prefix,
      lower(var.application_id),
      var.environment,
      local.region,
      lower(var.instance),
      trim(replace(lower(resource.key), "/[^a-z0-9]+/", "-"), "-"),
    ])
  }
  hashes = {
    for id, resource in local.requests : id => substr(sha256(jsonencode({
      application_id   = lower(var.application_id)
      environment      = var.environment
      location         = var.location
      instance         = lower(var.instance)
      naming_namespace = var.naming_namespace
      uniqueness_scope = lower(trimspace(var.uniqueness_scope))
      resource_type    = resource.resource_type
      parent           = lower(resource.parent)
      key              = resource.key
    })), 0, resource.resource_type == "storage_account" ? 12 : 8)
  }
  readable = {
    for id, resource in local.requests : id => resource.rule.compact ? replace(join("", local.tokens[id]), "-", "") : join("-", local.tokens[id])
  }
  generated = {
    for id, resource in local.requests : id => format(
      "%s%s%s",
      trim(substr(local.readable[id], 0, resource.rule.max - length(local.hashes[id]) - (resource.rule.compact ? 0 : 1)), "-"),
      resource.rule.compact ? "" : "-",
      local.hashes[id],
    )
  }
  names = {
    for id, resource in local.requests : id => resource.name != null ? resource.name : local.generated[id]
  }
  invalid_names = [
    for id, resource in local.requests : id
    if !(
      length(local.names[id]) >= resource.rule.min &&
      length(local.names[id]) <= resource.rule.max &&
      can(regex(resource.rule.pattern, local.names[id])) &&
      (resource.resource_type != "table" || !contains(["tables"], lower(local.names[id])))
    )
  ]
  identities = [
    for id, resource in local.requests : jsonencode([
      resource.resource_type == "filesystem" ? "container" : resource.resource_type,
      resource.resource_type == "storage_account" ? "global" : (
        resource.scope != null ? lower(resource.scope) : lower("${var.uniqueness_scope}/${resource.parent}")
      ),
      lower(local.names[id]),
    ])
  ]
}
