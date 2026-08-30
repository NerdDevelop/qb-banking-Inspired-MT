# qb-banking

Standalone **QBCore** banking by [Nerd Developer](https://nerd-developer.com).

Personal accounts, ATMs, online transfers, shared accounts, job/gang society money, bills, and police fines.

Drop-in replacement for the default `qb-core` `qb-banking` resource. Keep the folder name `qb-banking` so paychecks, phones, and boss menus keep working.

## Credits

**Nerd Developer**  
Website: https://nerd-developer.com  
Discord: https://discord.gg/987WJwwGmV

**QBCore Framework**  
Copyright (C) Joshua Eger  
https://github.com/qbcore-framework/qb-core

This resource is licensed under GNU GPL v3, same as QBCore.

## Requirements

| Resource | Required |
|---|---|
| [qb-core](https://github.com/qbcore-framework/qb-core) | Yes |
| [oxmysql](https://github.com/overextended/oxmysql) | Yes |
| [ox_lib](https://github.com/overextended/ox_lib) | Yes |
| [qb-target](https://github.com/qbcore-framework/qb-target) **or** [ox_target](https://github.com/overextended/ox_target) | Optional (marker + E fallback) |

Optional: police job metadata for fines (`PlayerData.metadata.policefines`). Society money uses `bossmenu_society` if that table exists, otherwise `qb_banking_society`.

## Install

1. Remove or stop the default `qb-banking` if you already have one. Do not run two banking resources.
2. Put this folder in `resources` and keep the name `qb-banking`.
3. In `server.cfg` start **oxmysql before** this resource:

```cfg
ensure oxmysql
ensure ox_lib
ensure qb-core
ensure qb-target
ensure qb-banking
```

4. Edit `config.lua` (coords, jobs, currency, bank name).
5. Restart the server, or `refresh` then `ensure qb-banking`.

Tables are created automatically. You can also import `install.sql`.

If you add the resource on a live server: `ensure qb-banking`, then **rejoin once**. After that, in-game restart works.

Save Lua files and `fxmanifest.lua` as UTF-8 **without BOM**. A BOM will stop the resource from starting (`unexpected symbol near '<\239>'`).

## Config

| Option | What it does |
|---|---|
| `Config.BankName` / `BankSub` | Header text in the UI |
| `Config.Currency` | Symbol shown on money |
| `Config.BankLocations` | Bank coords, blip, target |
| `Config.ATM_Models` | ATM props |
| `Config.CashItem` | `enabled = false` = normal QBCore cash |
| `Config.PoliceFines` | Pay qb-police fines into a society account |
| `Config.SocietyAccounts` | Jobs/gangs that get a society account |
| `Config.Target` | `auto`, `qb-target`, or `ox_target` |
| `Config.UseMarkers` | `auto` = marker + E if no target resource |
| `Config.RequireProximity` | Server-side bank/ATM distance check for money ops |
| `Config.MinTransferAmount` / `MaxTransferAmount` | Limits |

Add your extra jobs to `Config.SocietyAccounts`. If a job is not in that list, it will not show a society account.

## Switching from another bank

Player **cash** and **personal bank** live in qb-core (`players.money`). This resource does not reset or rewrite those values. If someone had $50,000 in the bank yesterday, they still have it after you start this script.

Job / gang society money and shared accounts are stored in SQL. On first start, with `Config.ImportOldBankData = true`, the script copies balances from common old tables **only when the new balance is 0**:

- `mt_banking_*`
- `bank_accounts` (stock qb-banking)
- `management_funds` (qb-management)

It will not overwrite a society account that already has money, and it never deletes the old tables.

Stop the old banking resource. Do not run two banks at the same time.

- Bank (eye): deposit / withdraw cash, transfer by **online server ID**, shared accounts, bills, stats
- ATM (eye): cash ↔ bank
- Shared accounts with invite-by-server-ID
- Job / gang society balances
- Compatible with qb-core paychecks (`GetAccountBalance` / `RemoveMoney`)

## Exports

```lua
exports['qb-banking']:CreateBill(citizenid, 'Parking ticket', 'police', 500)
exports['qb-banking']:AddSocietyMoney('police', 500)
exports['qb-banking']:RemoveMoney('police', 500)
exports['qb-banking']:GetSocietyBalance('police')
exports['qb-banking']:GetAccountBalance('police') -- alias used by qb-core
exports['qb-banking']:AddMoney('police', 500)
```

## Editing the UI

| File | What to change |
|---|---|
| `config.lua` | Bank name, locations, jobs, cash, limits |
| `web/index.css` | Colors (accent `#ff2d55`), spacing |
| `web/index.js` | Tabs, NUI events, amounts |
| `web/index.html` | Layout |

`web/index.js` is readable JavaScript, not a minified bundle.
