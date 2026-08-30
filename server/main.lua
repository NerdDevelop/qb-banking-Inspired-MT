--[[
    qb-banking
    Author: Nerd Developer
    https://nerd-developer.com | discord.gg/987WJwwGmV

    Built for QBCore Framework
    Copyright (C) QBCore Framework — https://github.com/qbcore-framework/qb-core
]]

local QBCore = exports['qb-core']:GetCoreObject()

local SocietyLookup = {}
for i = 1, #(Config.SocietyAccounts or {}) do
    SocietyLookup[Config.SocietyAccounts[i]] = true
end

local function toInt(value)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        return 0
    end
    return math.floor(n)
end

local function toIncomeFlag(value)
    if value == true or value == 1 or value == '1' or value == 'true' then
        return 1
    end
    return 0
end

local function clampDays(days, fallback, maxDays)
    local n = tonumber(days)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        n = fallback
    end
    n = math.floor(n)
    if n < 1 then
        return 1
    end
    if n > maxDays then
        return maxDays
    end
    return n
end

local function clampAmount(amount)
    local n = tonumber(amount)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        return nil
    end
    n = math.floor(n)
    if n < (Config.MinTransferAmount or 1) then
        return nil
    end
    if n > (Config.MaxTransferAmount or 5000000) then
        return nil
    end
    return n
end

local function playerName(player)
    local info = player.PlayerData.charinfo or {}
    local first = info.firstname or 'Unknown'
    local last = info.lastname or ''
    return (first .. ' ' .. last):gsub('%s+$', '')
end

local function decodeUsers(raw)
    if type(raw) == 'table' then
        return raw
    end
    if type(raw) ~= 'string' or raw == '' then
        return {}
    end
    local ok, users = pcall(json.decode, raw)
    if ok and type(users) == 'table' then
        return users
    end
    return {}
end

local function memberIdentifier(entry)
    if type(entry) == 'table' then
        return entry.identifier
    end
    return entry
end

local function generateCardNumber()
    return ('%04d %04d %04d %04d'):format(
        math.random(0, 9999),
        math.random(0, 9999),
        math.random(0, 9999),
        math.random(0, 9999)
    )
end

local function addTransaction(identifier, accountId, description, txType, amount, isIncome)
    MySQL.insert.await(
        'INSERT INTO qb_banking_transactions (account_id, identifier, description, type, amount, is_income) VALUES (?, ?, ?, ?, ?, ?)',
        { tostring(accountId or identifier), identifier, description, txType, toInt(amount), isIncome and 1 or 0 }
    )
end

--[[ Society ]]

local function scalarQuery(sql, params)
    local ok, result = pcall(function()
        return MySQL.scalar.await(sql, params)
    end)
    if not ok then
        return nil
    end
    return result
end

local function updateQuery(sql, params)
    local ok, result = pcall(function()
        return MySQL.update.await(sql, params)
    end)
    if not ok then
        return 0
    end
    return toInt(result)
end

local function getSocietyBalance(job)
    if not job or job == '' then
        return 0
    end

    local money = scalarQuery('SELECT money FROM bossmenu_society WHERE job = ?', { job })
    if money ~= nil then
        return toInt(money)
    end

    money = scalarQuery('SELECT money FROM qb_banking_society WHERE job = ?', { job })
    if money ~= nil then
        return toInt(money)
    end

    pcall(function()
        MySQL.insert.await('INSERT IGNORE INTO qb_banking_society (job, money) VALUES (?, 0)', { job })
    end)
    return 0
end

local function setSocietyBalance(job, amount)
    amount = math.max(0, toInt(amount))
    if updateQuery('UPDATE bossmenu_society SET money = ? WHERE job = ?', { amount, job }) > 0 then
        return
    end
    updateQuery(
        'INSERT INTO qb_banking_society (job, money) VALUES (?, ?) ON DUPLICATE KEY UPDATE money = VALUES(money)',
        { job, amount }
    )
end

local function creditSociety(job, amount)
    amount = toInt(amount)
    if not job or job == '' or amount <= 0 then
        return false
    end
    if updateQuery('UPDATE bossmenu_society SET money = money + ? WHERE job = ?', { amount, job }) > 0 then
        return true
    end
    return updateQuery(
        'INSERT INTO qb_banking_society (job, money) VALUES (?, ?) ON DUPLICATE KEY UPDATE money = money + VALUES(money)',
        { job, amount }
    ) > 0
end

local function debitSociety(job, amount)
    amount = toInt(amount)
    if not job or job == '' or amount <= 0 then
        return false
    end
    if updateQuery('UPDATE bossmenu_society SET money = money - ? WHERE job = ? AND money >= ?', { amount, job, amount }) > 0 then
        return true
    end
    return updateQuery(
        'UPDATE qb_banking_society SET money = money - ? WHERE job = ? AND money >= ?',
        { amount, job, amount }
    ) > 0
end

local function addSocietyMoney(job, amount)
    amount = toInt(amount)
    if not job or job == '' or amount == 0 then
        return false
    end
    if amount > 0 then
        return creditSociety(job, amount)
    end
    return debitSociety(job, -amount)
end

local function canUseSociety(player, job)
    local pdata = player.PlayerData
    return (pdata.job and pdata.job.name == job) or (pdata.gang and pdata.gang.name == job)
end

local function isSocietyOwner(player, job)
    local pdata = player.PlayerData
    if pdata.job and pdata.job.name == job and pdata.job.isboss then
        return true
    end
    if pdata.gang and pdata.gang.name == job and pdata.gang.isboss then
        return true
    end
    return false
end

--[[ Cash ]]

local function cashItemEnabled()
    local cfg = Config.CashItem
    return cfg and cfg.enabled and type(cfg.name) == 'string' and cfg.name ~= ''
end

local function itemWorth(item)
    local info = item.info or item.metadata or {}
    return toInt(info.worth or info.cash or info.amount or 0)
end

local function getPlayerCash(player)
    if not cashItemEnabled() then
        return toInt(player.Functions.GetMoney('cash') or 0)
    end

    if type(player.Functions.GetItemsByName) ~= 'function' then
        return toInt(player.Functions.GetMoney('cash') or 0)
    end

    local items = player.Functions.GetItemsByName(Config.CashItem.name) or {}
    local per = math.max(1, toInt(Config.CashItem.worthPerItem or 1))
    local total = 0
    local useWorth = (Config.CashItem.valueFrom or 'count') == 'worth'

    for i = 1, #items do
        if useWorth then
            total = total + itemWorth(items[i])
        else
            total = total + (toInt(items[i].amount) * per)
        end
    end

    return total
end

local function notifyItemBox(src, itemName, action)
    local item = QBCore.Shared.Items[itemName]
    if not item then
        return
    end
    pcall(function()
        TriggerClientEvent('inventory:client:ItemBox', src, item, action)
    end)
end

local function removePlayerCash(player, amount, reason)
    amount = toInt(amount)
    if amount <= 0 or getPlayerCash(player) < amount then
        return false
    end
    if not cashItemEnabled() then
        return player.Functions.RemoveMoney('cash', amount, reason)
    end

    local src = player.PlayerData.source
    local name = Config.CashItem.name

    if (Config.CashItem.valueFrom or 'count') == 'worth' then
        local items = player.Functions.GetItemsByName(name) or {}
        local remaining = amount
        for i = 1, #items do
            if remaining <= 0 then
                break
            end
            local worth = itemWorth(items[i])
            if worth > 0 then
                if not player.Functions.RemoveItem(name, 1, items[i].slot, reason) then
                    return false
                end
                remaining = remaining - worth
                if remaining < 0 then
                    player.Functions.AddItem(name, 1, false, { worth = -remaining }, reason)
                    remaining = 0
                    break
                end
            end
        end
        notifyItemBox(src, name, 'remove')
        return remaining <= 0
    end

    local per = math.max(1, toInt(Config.CashItem.worthPerItem or 1))
    if amount % per ~= 0 then
        return false
    end
    if not player.Functions.RemoveItem(name, amount / per, false, reason) then
        return false
    end
    notifyItemBox(src, name, 'remove')
    return true
end

local function addPlayerCash(player, amount, reason)
    amount = toInt(amount)
    if amount <= 0 then
        return false
    end
    if not cashItemEnabled() then
        return player.Functions.AddMoney('cash', amount, reason)
    end

    local src = player.PlayerData.source
    local name = Config.CashItem.name

    if (Config.CashItem.valueFrom or 'count') == 'worth' then
        if not player.Functions.AddItem(name, 1, false, { worth = amount }, reason) then
            return false
        end
        notifyItemBox(src, name, 'add')
        return true
    end

    local per = math.max(1, toInt(Config.CashItem.worthPerItem or 1))
    if amount % per ~= 0 then
        return false
    end
    if not player.Functions.AddItem(name, amount / per, false, false, reason) then
        return false
    end
    notifyItemBox(src, name, 'add')
    return true
end

--[[ Police fines ]]

local function policeCfg()
    return Config.PoliceFines or {}
end

local function policeFineId()
    return toInt(policeCfg().billId or -1)
end

local function getPoliceFineAmount(player)
    if policeCfg().enabled == false then
        return 0
    end
    local fines = player.PlayerData.metadata and player.PlayerData.metadata.policefines
    return toInt(fines and fines.amount or 0)
end

local function clearPoliceFines(player)
    local fines = player.PlayerData.metadata.policefines or { amount = 0 }
    fines.amount = 0
    player.Functions.SetMetaData('policefines', fines)
    if player.PlayerData.metadata.services then
        player.Functions.SetMetaData('services', false)
        TriggerClientEvent('QBCore:Notify', player.PlayerData.source, 'Your services have been unlocked', 'success', 8000)
    end
end

local function payPoliceFine(player, amount)
    amount = toInt(amount)
    if amount <= 0 then
        return true
    end
    if not player.Functions.RemoveMoney('bank', amount, 'police fines') then
        return false
    end
    addSocietyMoney(policeCfg().job or 'police', amount)
    clearPoliceFines(player)
    addTransaction(player.PlayerData.citizenid, player.PlayerData.citizenid, policeCfg().description or 'Police Fine', 'police', amount, false)
    TriggerClientEvent('QBCore:Notify', player.PlayerData.source, 'You paid your fines with total of $' .. amount, 'success', 8000)
    return true
end

--[[ Accounts / history ]]

local TX_COLUMNS = 'id, account_id, identifier, description, type, amount, is_income, created_at'

local function mapTransactions(rows)
    local list = {}
    for i = 1, #(rows or {}) do
        local row = rows[i]
        list[i] = {
            id = row.id,
            accountId = row.account_id,
            actorIdentifier = row.identifier,
            description = row.description,
            type = row.type,
            amount = toInt(row.amount),
            isIncome = toIncomeFlag(row.is_income),
            date = row.created_at,
        }
    end
    return list
end

local function historyFilter(identifier, accountId)
    if accountId and accountId ~= identifier then
        return 'account_id = ?', tostring(accountId)
    end
    return 'identifier = ?', identifier
end

local function getHistoryRows(identifier, accountId, limit)
    limit = limit or 50
    local where, value = historyFilter(identifier, accountId)
    return MySQL.query.await(
        ('SELECT %s FROM qb_banking_transactions WHERE %s ORDER BY id DESC LIMIT ?'):format(TX_COLUMNS, where),
        { value, limit }
    ) or {}
end

local function getSharedAccounts(citizenid)
    local needle = tostring(citizenid or ''):gsub('[%\\%%_]', '')
    local rows = MySQL.query.await(
        'SELECT id, holder, card_number, balance, owner, users, frozen FROM qb_banking_accounts WHERE owner = ? OR users LIKE ?',
        { citizenid, '%' .. needle .. '%' }
    ) or {}

    local accounts = {}
    for i = 1, #rows do
        local row = rows[i]
        local users = decodeUsers(row.users)
        local isOwner = row.owner == citizenid
        local isMember = isOwner
        if not isMember then
            for u = 1, #users do
                local entry = users[u]
                if entry == citizenid or memberIdentifier(entry) == citizenid then
                    isMember = true
                    break
                end
            end
        end
        if isMember then
            accounts[#accounts + 1] = {
                id = tostring(row.id),
                type = 'shared',
                holder = row.holder,
                cardNumber = row.card_number,
                balance = toInt(row.balance),
                owner = row.owner,
                users = users,
                isFrozen = toInt(row.frozen),
                isOwner = isOwner,
            }
        end
    end
    return accounts
end

local function getSharedAccount(accountId)
    local id = tonumber(accountId)
    if not id then
        return nil
    end
    return MySQL.single.await('SELECT * FROM qb_banking_accounts WHERE id = ?', { id })
end

local function hasSharedAccess(row, citizenid)
    if not row then
        return false
    end
    if row.owner == citizenid then
        return true
    end
    local users = decodeUsers(row.users)
    for i = 1, #users do
        if memberIdentifier(users[i]) == citizenid then
            return true
        end
    end
    return false
end

local function canViewAccount(player, accountId)
    if accountId == nil or accountId == '' then
        return true
    end
    local citizenid = player.PlayerData.citizenid
    if tostring(accountId) == tostring(citizenid) then
        return true
    end
    if type(accountId) == 'string' and not tonumber(accountId) then
        return canUseSociety(player, accountId)
    end
    return hasSharedAccess(getSharedAccount(accountId), citizenid)
end

local function buildAccounts(player)
    local citizenid = player.PlayerData.citizenid
    local accounts = {
        {
            id = citizenid,
            type = 'personal',
            holder = playerName(player),
            cardNumber = nil,
            balance = player.Functions.GetMoney('bank') or 0,
            owner = citizenid,
            users = {},
            isFrozen = 0,
            isOwner = true,
        },
    }

    local shared = getSharedAccounts(citizenid)
    for i = 1, #shared do
        accounts[#accounts + 1] = shared[i]
    end

    local job = player.PlayerData.job and player.PlayerData.job.name
    if job and job ~= 'unemployed' and job ~= 'none' and SocietyLookup[job] then
        accounts[#accounts + 1] = {
            id = job,
            type = 'job',
            holder = (Config.SocietyHolderNames and Config.SocietyHolderNames[job]) or job,
            cardNumber = nil,
            balance = getSocietyBalance(job),
            owner = nil,
            users = {},
            isFrozen = 0,
            isOwner = isSocietyOwner(player, job),
        }
    end

    local gang = player.PlayerData.gang and player.PlayerData.gang.name
    if gang and gang ~= 'none' and SocietyLookup[gang] and gang ~= job then
        accounts[#accounts + 1] = {
            id = gang,
            type = 'job',
            holder = (Config.SocietyHolderNames and Config.SocietyHolderNames[gang]) or gang,
            cardNumber = nil,
            balance = getSocietyBalance(gang),
            owner = nil,
            users = {},
            isFrozen = 0,
            isOwner = isSocietyOwner(player, gang),
        }
    end

    return accounts
end

local function getBills(player)
    local citizenid = player.PlayerData.citizenid
    local rows = MySQL.query.await(
        'SELECT id, identifier, description, type, amount, is_paid, created_at FROM qb_banking_bills WHERE identifier = ? AND is_paid = 0 ORDER BY id DESC',
        { citizenid }
    ) or {}

    local bills = {}
    local policeAmount = getPoliceFineAmount(player)
    if policeAmount > 0 then
        bills[1] = {
            id = policeFineId(),
            identifier = citizenid,
            description = policeCfg().description or 'Police Fine',
            type = 'police',
            amount = policeAmount,
            date = os.date('!%Y-%m-%d %H:%M:%S'),
            isPaid = 0,
        }
    end

    for i = 1, #rows do
        local row = rows[i]
        bills[#bills + 1] = {
            id = row.id,
            identifier = row.identifier,
            description = row.description,
            type = row.type,
            amount = toInt(row.amount),
            date = row.created_at,
            isPaid = toInt(row.is_paid),
        }
    end
    return bills
end

local function weeklySummary(identifier, accountId)
    local days = clampDays(Config.WeeklySummaryDays, 7, 31)
    local where, value = historyFilter(identifier, accountId)
    local row = MySQL.single.await(
        ('SELECT COALESCE(SUM(CASE WHEN is_income = 1 THEN amount ELSE 0 END), 0) AS received, COALESCE(SUM(CASE WHEN is_income = 0 THEN amount ELSE 0 END), 0) AS used FROM qb_banking_transactions WHERE %s AND created_at >= DATE_SUB(NOW(), INTERVAL %d DAY)'):format(where, days),
        { value }
    )
    return {
        totalReceived = toInt(row and row.received),
        totalUsed = toInt(row and row.used),
    }
end

local function buildStats(identifier, accountId)
    local where, value = historyFilter(identifier, accountId)
    local totals = MySQL.single.await(
        ('SELECT COUNT(*) AS totalCount, COALESCE(SUM(amount), 0) AS totalAmount FROM qb_banking_transactions WHERE %s'):format(where),
        { value }
    ) or {}

    local rows = MySQL.query.await(
        ('SELECT amount, is_income, created_at FROM qb_banking_transactions WHERE %s AND created_at >= DATE_SUB(NOW(), INTERVAL 14 DAY) ORDER BY id ASC'):format(where),
        { value }
    ) or {}

    local transactionData = {}
    for i = 1, #rows do
        transactionData[i] = {
            amount = toInt(rows[i].amount),
            date = rows[i].created_at,
            isIncome = toIncomeFlag(rows[i].is_income),
        }
    end

    return {
        totalCount = toInt(totals.totalCount),
        totalAmount = toInt(totals.totalAmount),
        transactionData = transactionData,
    }
end

local function buildBootstrap(player)
    local citizenid = player.PlayerData.citizenid
    return {
        user = {
            citizenid = citizenid,
            name = playerName(player),
            source = player.PlayerData.source,
        },
        currency = Config.Currency,
        ui = {
            bankName = Config.BankName or 'Maze Bank',
            bankSub = Config.BankSub or 'Personal Banking · Los Santos',
        },
        cash = getPlayerCash(player),
        bank = player.Functions.GetMoney('bank') or 0,
        accounts = buildAccounts(player),
        recentTransactions = mapTransactions(getHistoryRows(citizenid, nil, 12)),
        unpaidBills = getBills(player),
        weeklySummary = weeklySummary(citizenid),
        stats = buildStats(citizenid),
        atmPresets = Config.PresetATM_Amounts,
    }
end

--[[ Schema ]]

local function dbTableExists(name)
    return toInt(MySQL.scalar.await(
        'SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ?',
        { name }
    )) > 0
end

local function dbHasColumn(tableName, columnName)
    return toInt(MySQL.scalar.await(
        'SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?',
        { tableName, columnName }
    )) > 0
end

local function copyTableIfEmpty(oldName, newName)
    if not dbTableExists(oldName) then
        return 0
    end
    local count = toInt(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(newName)))
    if count > 0 then
        return 0
    end
    local ok = pcall(function()
        MySQL.query.await(('INSERT INTO `%s` SELECT * FROM `%s`'):format(newName, oldName))
    end)
    if not ok then
        return 0
    end
    return toInt(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(newName)))
end

local function importSocietyAmount(job, amount, sourceName)
    job = tostring(job or '')
    amount = toInt(amount)
    if job == '' or amount <= 0 then
        return false
    end
    local current = 0
    local boss = scalarQuery('SELECT money FROM bossmenu_society WHERE job = ?', { job })
    if boss ~= nil then
        current = toInt(boss)
    else
        current = toInt(scalarQuery('SELECT money FROM qb_banking_society WHERE job = ?', { job }))
    end
    if current > 0 then
        return false
    end
    setSocietyBalance(job, amount)
    print(('^3[qb-banking]^7 imported %s society $%s from %s'):format(job, amount, sourceName))
    return true
end

local function importOldBankData()
    if Config.ImportOldBankData == false then
        return
    end

    copyTableIfEmpty('mt_banking_accounts', 'qb_banking_accounts')
    copyTableIfEmpty('mt_banking_transactions', 'qb_banking_transactions')
    copyTableIfEmpty('mt_banking_bills', 'qb_banking_bills')
    copyTableIfEmpty('mt_banking_society', 'qb_banking_society')

    if dbTableExists('management_funds') and dbHasColumn('management_funds', 'job_name') and dbHasColumn('management_funds', 'amount') then
        local rows = MySQL.query.await('SELECT job_name, amount FROM management_funds') or {}
        for i = 1, #rows do
            importSocietyAmount(rows[i].job_name, rows[i].amount, 'management_funds')
        end
    end

    if dbTableExists('bank_accounts') then
        local hasType = dbHasColumn('bank_accounts', 'account_type')
        local hasName = dbHasColumn('bank_accounts', 'account_name')
        local hasBalance = dbHasColumn('bank_accounts', 'account_balance')
        local hasCitizen = dbHasColumn('bank_accounts', 'citizenid')
        local hasUsers = dbHasColumn('bank_accounts', 'users')

        if hasName and hasBalance and hasType then
            local jobs = MySQL.query.await(
                "SELECT account_name, account_balance FROM bank_accounts WHERE account_type IN ('job', 'gang')"
            ) or {}
            for i = 1, #jobs do
                importSocietyAmount(jobs[i].account_name, jobs[i].account_balance, 'bank_accounts')
            end

            if hasCitizen then
                local shared = MySQL.query.await(
                    "SELECT citizenid, account_name, account_balance, users FROM bank_accounts WHERE account_type = 'shared'"
                ) or {}
                for i = 1, #shared do
                    local row = shared[i]
                    local owner = tostring(row.citizenid or '')
                    local holder = tostring(row.account_name or 'Shared')
                    if owner ~= '' then
                        local exists = MySQL.scalar.await(
                            'SELECT id FROM qb_banking_accounts WHERE owner = ? AND holder = ? LIMIT 1',
                            { owner, holder }
                        )
                        if not exists then
                            local users = row.users
                            if type(users) ~= 'string' or users == '' then
                                users = '[]'
                            end
                            MySQL.insert.await(
                                'INSERT INTO qb_banking_accounts (holder, card_number, balance, owner, users, frozen) VALUES (?, ?, ?, ?, ?, 0)',
                                { holder:sub(1, 64), generateCardNumber(), toInt(row.account_balance), owner, users }
                            )
                            print(('^3[qb-banking]^7 imported shared account "%s" ($%s) from bank_accounts'):format(holder, toInt(row.account_balance)))
                        end
                    end
                end
            end
        end
    end
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `qb_banking_accounts` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `holder` VARCHAR(64) NOT NULL,
            `card_number` VARCHAR(32) NOT NULL,
            `balance` BIGINT NOT NULL DEFAULT 0,
            `owner` VARCHAR(50) NOT NULL,
            `users` LONGTEXT NOT NULL,
            `frozen` TINYINT(1) NOT NULL DEFAULT 0,
            PRIMARY KEY (`id`),
            KEY `owner` (`owner`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `qb_banking_transactions` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `account_id` VARCHAR(64) DEFAULT NULL,
            `identifier` VARCHAR(50) NOT NULL,
            `description` VARCHAR(255) NOT NULL,
            `type` VARCHAR(50) NOT NULL,
            `amount` INT NOT NULL,
            `is_income` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `identifier` (`identifier`),
            KEY `account_id` (`account_id`),
            KEY `created_at` (`created_at`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `qb_banking_bills` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `identifier` VARCHAR(50) NOT NULL,
            `description` VARCHAR(255) NOT NULL,
            `type` VARCHAR(50) NOT NULL,
            `amount` INT NOT NULL,
            `is_paid` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `identifier` (`identifier`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `qb_banking_society` (
            `job` VARCHAR(50) NOT NULL,
            `money` INT NOT NULL DEFAULT 0,
            PRIMARY KEY (`job`)
        )
    ]])

    pcall(function()
        importOldBankData()
    end)
end)

--[[ Callbacks ]]

local busy = {}
local atmHashes = {}
for i = 1, #(Config.ATM_Models or {}) do
    atmHashes[i] = joaat(Config.ATM_Models[i])
end

local function getPlayer(source)
    return QBCore.Functions.GetPlayer(source)
end

local function playerCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then
        return nil
    end
    return GetEntityCoords(ped)
end

local function isNearBank(src)
    local coords = playerCoords(src)
    if not coords then
        return false
    end
    local maxDist = Config.BankDistance or 4.0
    local locations = Config.BankLocations and Config.BankLocations.coords or {}
    for i = 1, #locations do
        if #(coords - locations[i]) <= maxDist then
            return true
        end
    end
    return false
end

local function isNearATM(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then
        return false
    end
    local coords = GetEntityCoords(ped)
    local maxDist = Config.ATMDistance or 2.5
    for i = 1, #atmHashes do
        local obj = GetClosestObjectOfType(coords.x, coords.y, coords.z, maxDist, atmHashes[i], false, false, false)
        if obj and obj ~= 0 then
            return true
        end
    end
    return false
end

local function atBank(src)
    return Config.RequireProximity == false or isNearBank(src)
end

local function atBankOrAtm(src)
    return Config.RequireProximity == false or isNearBank(src) or isNearATM(src)
end

-- where: 'bank' | 'cashpoint' (bank or ATM)
local function guarded(src, where, fn)
    if busy[src] then
        return false, 'Please wait'
    end
    if where == 'bank' and not atBank(src) then
        return false, 'You need to be at a bank'
    end
    if where == 'cashpoint' and not atBankOrAtm(src) then
        return false, 'You need to be at a bank or ATM'
    end

    busy[src] = true
    local ok, a, b = pcall(fn)
    busy[src] = nil
    if not ok then
        print(('[qb-banking] callback error: %s'):format(a))
        return false, 'Request failed'
    end
    return a, b
end

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)

lib.callback.register('qb-banking:server:getBootstrap', function(source)
    local player = getPlayer(source)
    if not player then
        return false
    end
    return buildBootstrap(player)
end)

lib.callback.register('qb-banking:server:getAccounts', function(source)
    local player = getPlayer(source)
    return player and buildAccounts(player) or {}
end)

lib.callback.register('qb-banking:server:getHistory', function(source, data)
    local player = getPlayer(source)
    if not player then
        return {}
    end
    local accountId = type(data) == 'table' and data.accountId or nil
    if not canViewAccount(player, accountId) then
        return {}
    end
    return mapTransactions(getHistoryRows(player.PlayerData.citizenid, accountId, 80))
end)

lib.callback.register('qb-banking:server:getBills', function(source)
    local player = getPlayer(source)
    return player and getBills(player) or {}
end)

lib.callback.register('qb-banking:server:getWeeklySummary', function(source, data)
    local player = getPlayer(source)
    if not player then
        return { totalReceived = 0, totalUsed = 0 }
    end
    local accountId = type(data) == 'table' and data.accountId or nil
    if not canViewAccount(player, accountId) then
        return { totalReceived = 0, totalUsed = 0 }
    end
    return weeklySummary(player.PlayerData.citizenid, accountId)
end)

lib.callback.register('qb-banking:server:getStats', function(source, data)
    local player = getPlayer(source)
    if not player then
        return { totalCount = 0, totalAmount = 0, transactionData = {} }
    end
    local accountId = type(data) == 'table' and data.accountId or nil
    if not canViewAccount(player, accountId) then
        return { totalCount = 0, totalAmount = 0, transactionData = {} }
    end
    return buildStats(player.PlayerData.citizenid, accountId)
end)

lib.callback.register('qb-banking:server:deleteHistory', function(source)
    local player = getPlayer(source)
    if not player then
        return false
    end
    MySQL.update.await('DELETE FROM qb_banking_transactions WHERE identifier = ?', { player.PlayerData.citizenid })
    return true
end)

lib.callback.register('qb-banking:server:payBill', function(source, billId)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        billId = tonumber(billId)
        if not player or not billId then
            return false
        end
        if billId == policeFineId() then
            return payPoliceFine(player, getPoliceFineAmount(player))
        end

        local bill = MySQL.single.await(
            'SELECT * FROM qb_banking_bills WHERE id = ? AND identifier = ? AND is_paid = 0',
            { billId, player.PlayerData.citizenid }
        )
        if not bill then
            return false
        end

        local amount = toInt(bill.amount)
        if amount <= 0 then
            return false
        end
        if not player.Functions.RemoveMoney('bank', amount, 'banking-bill') then
            return false
        end
        local marked = updateQuery(
            'UPDATE qb_banking_bills SET is_paid = 1 WHERE id = ? AND identifier = ? AND is_paid = 0',
            { billId, player.PlayerData.citizenid }
        )
        if marked < 1 then
            player.Functions.AddMoney('bank', amount, 'banking-bill-refund')
            return false
        end
        addTransaction(player.PlayerData.citizenid, player.PlayerData.citizenid, bill.description, bill.type or 'bill', amount, false)
        return true
    end)
end)

lib.callback.register('qb-banking:server:payAllBills', function(source)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        if not player then
            return false
        end

        local bills = getBills(player)
        local total = 0
        local hasPoliceFine = false
        for i = 1, #bills do
            local amount = toInt(bills[i].amount)
            if amount > 0 then
                total = total + amount
            end
            if bills[i].id == policeFineId() then
                hasPoliceFine = true
            end
        end
        if total <= 0 then
            return true
        end
        if (player.Functions.GetMoney('bank') or 0) < total then
            return false
        end
        if not player.Functions.RemoveMoney('bank', total, 'banking-bills') then
            return false
        end

        if hasPoliceFine then
            local policeAmount = getPoliceFineAmount(player)
            if policeAmount > 0 then
                addSocietyMoney(policeCfg().job or 'police', policeAmount)
                clearPoliceFines(player)
            end
        end

        MySQL.update.await('UPDATE qb_banking_bills SET is_paid = 1 WHERE identifier = ? AND is_paid = 0', { player.PlayerData.citizenid })
        addTransaction(player.PlayerData.citizenid, player.PlayerData.citizenid, 'Paid all bills', 'bill', total, false)
        return true
    end)
end)

lib.callback.register('qb-banking:server:transferMoney', function(source, data)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        if not player or type(data) ~= 'table' then
            return false, 'Invalid request'
        end

        local targetId = tonumber(data.id)
        local amount = clampAmount(data.amount)
        local comment = tostring(data.comment or ''):sub(1, 64)
        if not targetId or not amount then
            return false, 'Invalid amount or player ID'
        end
        if targetId == source then
            return false, 'You cannot transfer to yourself'
        end

        local target = QBCore.Functions.GetPlayer(targetId)
        if not target then
            return false, 'Player is not online'
        end
        if not player.Functions.RemoveMoney('bank', amount, 'banking-transfer') then
            return false, 'Insufficient bank balance'
        end

        target.Functions.AddMoney('bank', amount, 'banking-transfer')
        local desc = comment ~= '' and comment or ('Transfer to ' .. playerName(target))
        addTransaction(player.PlayerData.citizenid, player.PlayerData.citizenid, desc, 'transfer', amount, false)
        addTransaction(target.PlayerData.citizenid, target.PlayerData.citizenid, 'Transfer from ' .. playerName(player), 'transfer', amount, true)
        return true, 'Sent ' .. (Config.Currency.symbol or '$') .. amount
    end)
end)

lib.callback.register('qb-banking:server:createSharedAccount', function(source, data)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        if not player or type(data) ~= 'table' then
            return false, 'Invalid request'
        end

        local holder = tostring(data.holder or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if #holder < 2 then
            return false, 'Use at least 2 characters'
        end

        local owned = toInt(MySQL.scalar.await('SELECT COUNT(*) FROM qb_banking_accounts WHERE owner = ?', { player.PlayerData.citizenid }))
        if owned >= (Config.MaxSharedAccountsPerPlayer or 5) then
            return false, 'Account limit reached'
        end

        local deposit = toInt(data.initialDeposit)
        if deposit < 0 or (deposit > 0 and not clampAmount(deposit)) then
            return false, 'Invalid deposit'
        end
        if deposit > 0 then
            if not player.Functions.RemoveMoney('bank', deposit, 'banking-shared-open') then
                return false, 'Insufficient bank balance'
            end
        end

        local id = MySQL.insert.await(
            'INSERT INTO qb_banking_accounts (holder, card_number, balance, owner, users, frozen) VALUES (?, ?, ?, ?, ?, 0)',
            { holder:sub(1, 64), generateCardNumber(), deposit, player.PlayerData.citizenid, '[]' }
        )
        if not id then
            if deposit > 0 then
                player.Functions.AddMoney('bank', deposit, 'banking-shared-open-refund')
            end
            return false, 'Could not create account'
        end
        if deposit > 0 then
            addTransaction(player.PlayerData.citizenid, id, 'Initial deposit', 'deposit', deposit, true)
        end
        return true, tostring(id)
    end)
end)

lib.callback.register('qb-banking:server:deleteAccount', function(source, accountId)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        local row = getSharedAccount(accountId)
        if not player or not row or row.owner ~= player.PlayerData.citizenid then
            return false
        end
        local balance = toInt(row.balance)
        local deleted = updateQuery(
            'DELETE FROM qb_banking_accounts WHERE id = ? AND owner = ? AND balance = ?',
            { row.id, player.PlayerData.citizenid, balance }
        )
        if deleted < 1 then
            return false
        end
        if balance > 0 then
            player.Functions.AddMoney('bank', balance, 'banking-shared-close')
        end
        return true
    end)
end)

lib.callback.register('qb-banking:server:withdrawFromAccount', function(source, accountId, amount)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        amount = clampAmount(amount)
        if not player or not amount then
            return false
        end

        local citizenid = player.PlayerData.citizenid
        if type(accountId) == 'string' and not tonumber(accountId) then
            if not isSocietyOwner(player, accountId) then
                return false
            end
            if not debitSociety(accountId, amount) then
                return false
            end
            if not player.Functions.AddMoney('bank', amount, 'banking-society-withdraw') then
                creditSociety(accountId, amount)
                return false
            end
            addTransaction(citizenid, accountId, 'Society withdrawal', 'withdraw', amount, false)
            return true
        end

        local row = getSharedAccount(accountId)
        if not hasSharedAccess(row, citizenid) or toInt(row.frozen) == 1 then
            return false
        end
        local moved = updateQuery(
            'UPDATE qb_banking_accounts SET balance = balance - ? WHERE id = ? AND frozen = 0 AND balance >= ?',
            { amount, row.id, amount }
        )
        if moved < 1 then
            return false
        end
        if not player.Functions.AddMoney('bank', amount, 'banking-shared-withdraw') then
            MySQL.update.await('UPDATE qb_banking_accounts SET balance = balance + ? WHERE id = ?', { amount, row.id })
            return false
        end
        addTransaction(citizenid, row.id, 'Account withdrawal', 'withdraw', amount, false)
        return true
    end)
end)

lib.callback.register('qb-banking:server:depositToAccount', function(source, accountId, amount)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        amount = clampAmount(amount)
        if not player or not amount then
            return false
        end

        local citizenid = player.PlayerData.citizenid
        if not player.Functions.RemoveMoney('bank', amount, 'banking-account-deposit') then
            return false
        end

        if type(accountId) == 'string' and not tonumber(accountId) then
            if not canUseSociety(player, accountId) then
                player.Functions.AddMoney('bank', amount, 'banking-deposit-refund')
                return false
            end
            if not creditSociety(accountId, amount) then
                player.Functions.AddMoney('bank', amount, 'banking-deposit-refund')
                return false
            end
            addTransaction(citizenid, accountId, 'Society deposit', 'deposit', amount, true)
            return true
        end

        local row = getSharedAccount(accountId)
        if not hasSharedAccess(row, citizenid) or toInt(row.frozen) == 1 then
            player.Functions.AddMoney('bank', amount, 'banking-deposit-refund')
            return false
        end
        MySQL.update.await('UPDATE qb_banking_accounts SET balance = balance + ? WHERE id = ?', { amount, row.id })
        addTransaction(citizenid, row.id, 'Account deposit', 'deposit', amount, true)
        return true
    end)
end)

lib.callback.register('qb-banking:server:addUserToAccount', function(source, accountId, userId)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        local row = getSharedAccount(accountId)
        if not player or not row or row.owner ~= player.PlayerData.citizenid then
            return { success = false, message = 'No permission' }
        end

        local target = QBCore.Functions.GetPlayer(tonumber(userId))
        if not target then
            return { success = false, message = 'Player is not online' }
        end
        if target.PlayerData.citizenid == row.owner then
            return { success = false, message = 'Owner is already on the account' }
        end

        local users = decodeUsers(row.users)
        if #users >= (Config.MaxAccountUsers or 8) then
            return { success = false, message = 'User limit reached' }
        end
        for i = 1, #users do
            if memberIdentifier(users[i]) == target.PlayerData.citizenid then
                return { success = false, message = 'Already a member' }
            end
        end

        users[#users + 1] = {
            identifier = target.PlayerData.citizenid,
            name = playerName(target),
        }
        MySQL.update.await('UPDATE qb_banking_accounts SET users = ? WHERE id = ?', { json.encode(users), row.id })
        return { success = true, userName = playerName(target) }
    end)
end)

lib.callback.register('qb-banking:server:removeUserFromAccount', function(source, accountId, identifier)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        local row = getSharedAccount(accountId)
        if not player or not row or row.owner ~= player.PlayerData.citizenid then
            return false
        end

        identifier = tostring(identifier or '')
        if identifier == '' then
            return false
        end

        local users = decodeUsers(row.users)
        local nextUsers = {}
        for i = 1, #users do
            if memberIdentifier(users[i]) ~= identifier then
                nextUsers[#nextUsers + 1] = users[i]
            end
        end
        MySQL.update.await('UPDATE qb_banking_accounts SET users = ? WHERE id = ?', { json.encode(nextUsers), row.id })
        return true
    end)
end)

lib.callback.register('qb-banking:server:renameAccount', function(source, accountId, newName)
    return guarded(source, 'bank', function()
        local player = getPlayer(source)
        local row = getSharedAccount(accountId)
        newName = tostring(newName or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if not player or not row or row.owner ~= player.PlayerData.citizenid or #newName < 2 then
            return false
        end
        MySQL.update.await('UPDATE qb_banking_accounts SET holder = ? WHERE id = ?', { newName:sub(1, 64), row.id })
        return true
    end)
end)

lib.callback.register('qb-banking:server:ATMwithdraw', function(source, amount)
    return guarded(source, 'cashpoint', function()
        local player = getPlayer(source)
        amount = clampAmount(amount)
        if not player or not amount then
            return false
        end
        if not player.Functions.RemoveMoney('bank', amount, 'atm-withdraw') then
            return false
        end
        if not addPlayerCash(player, amount, 'atm-withdraw') then
            player.Functions.AddMoney('bank', amount, 'atm-withdraw-refund')
            return false
        end
        addTransaction(player.PlayerData.citizenid, player.PlayerData.citizenid, 'ATM withdrawal', 'atm', amount, false)
        return true
    end)
end)

lib.callback.register('qb-banking:server:ATMdeposit', function(source, amount)
    return guarded(source, 'cashpoint', function()
        local player = getPlayer(source)
        amount = clampAmount(amount)
        if not player or not amount then
            return false
        end
        if not removePlayerCash(player, amount, 'atm-deposit') then
            return false
        end
        player.Functions.AddMoney('bank', amount, 'atm-deposit')
        addTransaction(player.PlayerData.citizenid, player.PlayerData.citizenid, 'ATM deposit', 'atm', amount, true)
        return true
    end)
end)

--[[ Exports ]]

exports('CreateBill', function(citizenid, description, billType, amount)
    amount = toInt(amount)
    if not citizenid or amount <= 0 then
        return false
    end
    MySQL.insert(
        'INSERT INTO qb_banking_bills (identifier, description, type, amount, is_paid) VALUES (?, ?, ?, ?, 0)',
        { citizenid, tostring(description or 'Bill'):sub(1, 255), tostring(billType or 'bill'):sub(1, 50), amount }
    )
    return true
end)

exports('AddSocietyMoney', addSocietyMoney)
exports('GetSocietyBalance', getSocietyBalance)

-- qb-management / qb-core paycheck / lb-phone
exports('GetAccountBalance', getSocietyBalance)
exports('GetAccount', getSocietyBalance)

exports('AddMoney', function(account, amount)
    amount = toInt(amount)
    if amount <= 0 then
        return false
    end
    return creditSociety(account, amount)
end)

exports('RemoveMoney', function(account, amount)
    amount = toInt(amount)
    if amount <= 0 then
        return false
    end
    return debitSociety(account, amount)
end)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    print('^2[qb-banking]^7 started')
end)

local function societyEventFromResource()
    return GetInvokingResource() ~= nil
end

AddEventHandler('qb-bossmenu:server:addAccountMoney', function(job, amount)
    if not societyEventFromResource() then
        return
    end
    addSocietyMoney(job, amount)
end)

AddEventHandler('qb-bossmenu:server:removeAccountMoney', function(job, amount)
    if not societyEventFromResource() then
        return
    end
    addSocietyMoney(job, -toInt(amount))
end)

AddEventHandler('qb-bossmenu:server:societyMoney', function(job, amount)
    if not societyEventFromResource() then
        return
    end
    addSocietyMoney(job, amount)
end)
