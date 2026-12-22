# Economy (`economy` 0.1.0)

A parent module: the **city treasury**. One shared balance of gold with a short ledger of what
came in and went out. Gold only reaches it through other modules, and later spending (guards,
repairs, events) goes through `spend()`. Saved in this module's documents as `treasury`.

Its realtime channel `economy` answers `{"op":"treasury"}` with the balance and the latest ledger
rows, and offers every other op to its parts. Service `economy.core`: `deposit`, `spend`,
`balance`, `ledger`, `send_to`, `deny`, `add_part`, `remove_part`.

| Part | What it adds |
|---|---|
| [`economy-recovery`](recovery/) | the recovery shelf for lost death-bag items (buy back, then market, then sold off) |

Without parts the treasury only shows its balance. Tests: `tests/economy_test.gd`.
