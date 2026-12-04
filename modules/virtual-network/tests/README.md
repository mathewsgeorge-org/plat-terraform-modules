# Tests

From the virtual-network module directory, run the focused mocked naming tests:

```powershell
terraform init -backend=false -input=false
terraform test '-filter=tests\naming.tftest.hcl'
```

The eight cases cover root/child generation, explicit and reserved overrides,
independent delegation scopes, service enum/resource ID/addressing passthrough,
IPAM naming, standalone compatibility and reverse peering source uniqueness.
They mock providers and do not contact Azure.

On Windows, quote the filter and use backslashes. A mismatched filter may return
exit code zero while running no tests; require a nonzero passed-test count.

Run the inherited mocked unit suite separately:

```powershell
terraform init -backend=false -input=false '-test-directory=tests\unit'
terraform test '-test-directory=tests\unit'
```

Inherited explicit test/fixture names are intentional compatibility and
import/adoption checks. Root module call sites now supply naming identity.
Tests under `integration` deploy real Azure resources and require separate
authorization and authentication; they are not part of offline validation.
