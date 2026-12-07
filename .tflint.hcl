config {
  # Inspect local child modules without linting downloaded dependencies.
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
