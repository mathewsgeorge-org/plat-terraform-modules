SHELL := pwsh.exe
.SHELLFLAGS := -NoLogo -NoProfile -NonInteractive -Command
.DEFAULT_GOAL := help
.NOTPARALLEL:

TERRAFORM ?= terraform
RUN_TERRAFORM = $$ErrorActionPreference = 'Stop'; & "$(TERRAFORM)"
MODULES := naming virtual-network storage-account
RESOURCE_MODULES := virtual-network storage-account

.PHONY: help test $(addprefix init-,$(MODULES)) \
	$(addprefix validate-,$(MODULES)) $(addprefix test-,$(MODULES)) \
	$(addprefix unit-,$(RESOURCE_MODULES)) $(addprefix example-,$(RESOURCE_MODULES))

help:
	@Write-Output 'Run from the repository root using GNU Make and PowerShell 7.'
	@Write-Output 'make test-naming                 Shared naming tests'
	@Write-Output 'make test-virtual-network        VNet naming integration tests (mocked)'
	@Write-Output 'make test-storage-account        Storage naming integration tests (mocked)'
	@Write-Output 'make test                        Run all three focused test suites'
	@Write-Output 'make unit-virtual-network        Inherited VNet unit tests (mocked)'
	@Write-Output 'make unit-storage-account        Inherited Storage unit tests (mocked)'
	@Write-Output 'make validate-<module>           Initialize, check formatting and validate'
	@Write-Output 'make example-<resource-module>   Validate the retained default example'
	@Write-Output 'Documentation: docs\testing.md. No targets deploy Azure resources.'

test: $(addprefix test-,$(MODULES))

$(addprefix init-,$(MODULES)): init-%:
	$(RUN_TERRAFORM) '-chdir=modules\$*' init -backend=false -input=false -no-color; exit $$LASTEXITCODE

$(addprefix validate-,$(MODULES)): validate-%: init-%
	$(RUN_TERRAFORM) '-chdir=modules\$*' fmt -check -recursive; exit $$LASTEXITCODE
	$(RUN_TERRAFORM) '-chdir=modules\$*' validate -no-color; exit $$LASTEXITCODE

$(addprefix test-,$(MODULES)): test-%: validate-%
	$(RUN_TERRAFORM) '-chdir=modules\$*' test '-filter=tests\naming.tftest.hcl' -no-color; exit $$LASTEXITCODE

$(addprefix unit-,$(RESOURCE_MODULES)): unit-%: validate-%
	$(RUN_TERRAFORM) '-chdir=modules\$*' init -backend=false -input=false '-test-directory=tests\unit' -no-color; exit $$LASTEXITCODE
	$(RUN_TERRAFORM) '-chdir=modules\$*' test '-test-directory=tests\unit' -no-color; exit $$LASTEXITCODE

$(addprefix example-,$(RESOURCE_MODULES)): example-%:
	$(RUN_TERRAFORM) '-chdir=modules\$*\examples\default' init -backend=false -input=false -no-color; exit $$LASTEXITCODE
	$(RUN_TERRAFORM) '-chdir=modules\$*\examples\default' fmt -check -recursive; exit $$LASTEXITCODE
	$(RUN_TERRAFORM) '-chdir=modules\$*\examples\default' validate -no-color; exit $$LASTEXITCODE
