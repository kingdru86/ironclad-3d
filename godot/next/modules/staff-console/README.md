# Staff console family (client)

The staff console page is one parent module and four tab parts. Each part is its own module with
its own switch; it lists `staff-console` as its dependency and lives in a sub-folder here. The
server's staff routes are core (`/v1/admin/...`) or belong to the messenger and activity center,
and are unchanged; the server checks every permission on every request.

| Module | Folder | Tab | Shown to accounts with |
|---|---|---|---|
| `staff-console` (parent) | `./` | The page (slot `page.staff`), heading, tab buttons, status line and the permission gate | (the core shows the console to staff) |
| `staff-console-accounts` | `accounts/` | Accounts: search, set level, grant/deny/clear permissions | `accounts.read` |
| `staff-console-audit` | `audit/` | Audit log: the newest 40 entries | `audit.read` |
| `staff-console-reports` | `reports/` | Reports: message reports (close) and post reports (dismiss or remove) | `content.moderate` or `reports.review` |
| `staff-console-modules` | `modules/` | Modules: turn server modules on or off | `server.manage` |

The permission gate: when the account's permissions are known (the dashboard context's `account`),
a tab shows only for accounts holding one of the permissions above, and the console opens on the
first tab shown. When they are not known every tab shows, as before, and the server's refusal is
shown. With no parts the page says that no staff tools are switched on.

## How the parts plug in

The parent publishes a hub (`provider.gd`, Engine metadata `staff_console_hub`). A part registers
when enabled and offers `staff_tab()`, `staff_open(page)` and `staff_reply(page, result)`; the page
gives it `body`, `ask`, `say`, `show_tab`, `showing` and the themed widgets of `module_page.gd`.
Tabs keep the original order: Accounts, Audit, Reports, Modules. Parts never call each other.

## Tests

- `tests/module_pages_test.gd` (`_staff`): the original console checks, with every part on.
- `tests/staff_console_family_test.gd`: the parent alone, each part alone, a part without its
  parent, the permission gate, and the module manager's start and stop order.
