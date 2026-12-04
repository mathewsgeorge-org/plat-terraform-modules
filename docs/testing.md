# Testing individual modules with Make

Run these commands from the repository root. The root `Makefile` targets Windows
with GNU Make >= 4.0, PowerShell 7 (`pwsh.exe`) and Terraform >= 1.10, < 2.0 on PATH.
Some distributions name GNU Make `mingw32-make.exe`; use that command instead of
`make` if applicable. This repository does not install Make or change your PATH.

## Focused tests

```powershell
make help
make test-naming
make test-virtual-network
make test-storage-account
```

Each individual target:

1. Initializes that module with `-backend=false -input=false`.
2. Checks Terraform formatting without rewriting files.
3. Runs `terraform validate`.
4. Runs only the module's `tests\naming.tftest.hcl` suite.

The shared naming suite checks exact stable names, resource-specific rules,
length limits, invalid inputs, explicit overrides and collisions. The VNet and
Storage suites check shared naming integration, configurable children and
preserved settings using mocked providers.

To run all three focused suites:

```powershell
make test
```

Targets are deliberately sequential, including when Make receives `-j`, so
commands cannot compete over initialization files or test state in a module.
Failures stop Make and return a nonzero exit code.

## Additional checks

| Target | Action |
| --- | --- |
| `make init-naming` | Initialize only the naming module |
| `make init-virtual-network` | Initialize only VNet |
| `make init-storage-account` | Initialize only Storage |
| `make validate-naming` | Initialize, formatting-check and validate naming |
| `make validate-virtual-network` | Initialize, formatting-check and validate VNet |
| `make validate-storage-account` | Initialize, formatting-check and validate Storage |
| `make unit-virtual-network` | Validate VNet, initialize its unit fixtures and run inherited mocked unit tests |
| `make unit-storage-account` | Validate Storage, initialize its unit fixtures and run inherited mocked unit tests |
| `make example-virtual-network` | Initialize and validate the retained VNet default example |
| `make example-storage-account` | Initialize and validate the retained Storage default example |

Only the `default` example remains within each copied module. There is no root
examples directory. Example targets perform no plan or apply.

The unit targets explicitly select `tests\unit`, not `tests\integration`.
Mocked tests may use Terraform's `command = apply`, but the providers in these
suites are mocked: this does not deploy to Azure.

## Dependencies and safety

Initialization downloads the declared providers and any pinned upstream utility
modules, so initial runs require network access. Existing dependency locks are
respected; the Makefile never adds `-upgrade`.

No target logs in to Azure, creates drive aliases, changes global Git settings,
deploys/destroys infrastructure or starts a detached/background service.
Normal Terraform initialization caches and dependency lock files may be written
under the selected module or default example.

Live integration tests are deliberately excluded. See
[the acceptance guidance](../tests/integration/README.md) before considering
an explicitly approved cloud deployment.

## Troubleshooting

- **Make not found:** install GNU Make >= 4.0 using your approved Windows tooling,
  or use `mingw32-make.exe` if already installed.
- **PowerShell not found:** install PowerShell 7 or supply its executable:
  `make test-naming "SHELL=C:\Program Files\PowerShell\7\pwsh.exe"`.
- **Terraform not found:** select its executable explicitly:
  `make test-naming "TERRAFORM=C:\Program Files\terraform\terraform.exe"`.
- **Formatting failure:** run `terraform -chdir=modules\<module> fmt -recursive`,
  review those formatting changes and retry.
- **Long Windows paths:** use a shorter normal checkout location or your approved
  long-path setup. These targets do not create substitute drives as a workaround.
- **Zero tests / unknown test file:** Windows Terraform requires the native
  backslash in the quoted filter. The Makefile supplies
  `'-filter=tests\naming.tftest.hcl'`. Expect executed test cases, not just an exit
  status of zero.
