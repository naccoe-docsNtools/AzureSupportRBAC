# Azure Support RBAC

`CSP-Support-RBAC.ps1` assigns the built-in **Reader** and **Support Request
Contributor** roles to the specified foreign group at selected customer
subscription scopes.
The default group ID is `be91da48-b70b-4c1c-a8d5-4c4f3378db36`; pass
`-ForeignGroupId` to use another group. Existing role assignments are not
removed or changed.

## Requirements

- PowerShell with the `Az.Accounts` and `Az.Resources` modules.
- A customer-tenant identity authorized to read and create role assignments
  on the selected subscriptions.
- An established partner relationship and any required support entitlement.
  The script does not configure or verify these.

## Run

```powershell
./CSP-Support-RBAC.ps1 -DryRun
./CSP-Support-RBAC.ps1
```

Select one customer tenant and the enabled subscriptions to process. Review the
displayed tenant, group, roles, and subscriptions, then type `APPLY` to
continue. The live run also prompts for confirmation before each new
assignment. The dry run makes no role assignments but still requires `APPLY`.

The script checks each role independently and skips an assignment if it finds
the same group, role name, and subscription scope. Results are saved to a CSV
in the current directory; use
`-ReportPath` to choose another location. Verify the report and test support
access separately.
