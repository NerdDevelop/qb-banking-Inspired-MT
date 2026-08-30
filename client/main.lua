--[[
    qb-banking
    Author: Nerd Developer
    https://nerd-developer.com | discord.gg/987WJwwGmV

    Built for QBCore Framework
    Copyright (C) QBCore Framework — https://github.com/qbcore-framework/qb-core
]]

local isOpen = false
local currentSurface = nil
local hidHudForAtm = false
local nuiReady = false
local bankBlips = {}
local qbZoneNames = {}
local oxZoneIds = {}
local targetSystem = nil
local useMarkers = false
local atmHashes = {}

for i = 1, #(Config.ATM_Models or {}) do
    atmHashes[i] = joaat(Config.ATM_Models[i])
end

local function resourceStarted(name)
    return GetResourceState(name) == 'started'
end

local function notify(description, ntype)
    if lib and lib.notify then
        lib.notify({
            title = 'Bank',
            description = description,
            type = ntype or 'inform',
        })
        return
    end
    local mapped = ntype
    if ntype == 'inform' then
        mapped = 'primary'
    end
    TriggerEvent('QBCore:Notify', description, mapped or 'primary')
end

local function requestAnimDict(dict, timeoutMs)
    if lib and lib.requestAnimDict then
        lib.requestAnimDict(dict, timeoutMs)
        return HasAnimDictLoaded(dict)
    end
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + (timeoutMs or 1500)
    while not HasAnimDictLoaded(dict) and GetGameTimer() < deadline do
        Wait(10)
    end
    return HasAnimDictLoaded(dict)
end

local function playerPed()
    if cache and cache.ped then
        return cache.ped
    end
    return PlayerPedId()
end

local function setInterfaceHudVisible(visible)
    if not resourceStarted('mt_interface') then
        return
    end
    pcall(function()
        exports['mt_interface']:toggleHud(visible)
    end)
end

local function nui(msgType, data)
    SendNUIMessage({
        type = msgType,
        data = data or {},
    })
end

local function dropFocus()
    isOpen = false
    currentSurface = nil

    if hidHudForAtm then
        setInterfaceHudVisible(true)
        hidHudForAtm = false
    end

    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end

local function forceClose()
    dropFocus()
    nui('banking:close', {})
end

local function closeBanking()
    if not isOpen then
        SetNuiFocus(false, false)
        return
    end
    forceClose()
end

local function waitForNui(timeoutMs)
    local deadline = GetGameTimer() + (timeoutMs or 8000)
    while not nuiReady and GetGameTimer() < deadline do
        Wait(50)
    end
    return nuiReady
end

local function openBanking(surface)
    if isOpen then
        return
    end

    if not waitForNui(8000) then
        print('[qb-banking] NUI not ready yet. Try opening the bank again.')
        return
    end

    local bootstrap = lib.callback.await('qb-banking:server:getBootstrap', false)
    if not bootstrap then
        notify('Could not load your account. Try again.', 'error')
        return
    end

    isOpen = true
    currentSurface = surface or 'bank'

    nui('banking:open', {
        surface = currentSurface,
        bootstrap = bootstrap,
    })

    if currentSurface == 'atm' then
        setInterfaceHudVisible(false)
        hidHudForAtm = true
    end

    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)
end

local function playAtmAnim()
    local anim = Config.ATM_Animation
    if not anim or not anim.dict then
        return
    end

    local ped = playerPed()
    if not requestAnimDict(anim.dict, 1500) then
        return
    end

    TaskPlayAnim(ped, anim.dict, anim.name, 8.0, -8.0, -1, anim.flag or 49, 0, false, false, false)

    local duration = GetAnimDuration(anim.dict, anim.name)
    if duration and duration > 0 then
        Wait(math.floor(duration * 1000))
    end

    ClearPedTasks(ped)
end

local function nuiReply(cb, value)
    cb(value == nil and { ok = true } or value)
end

-- NUI callbacks cannot yield. Use async lib.callback, not await.
local function nuiCallback(event, data, cb, fallback)
    lib.callback(event, false, function(result, extra)
        if result == nil then
            cb(fallback)
            return
        end
        if extra ~= nil then
            cb({ success = result, message = extra })
            return
        end
        cb(result)
    end, data)
end

RegisterNUICallback('banking:ready', function(_, cb)
    nuiReady = true
    nuiReply(cb, { ok = true })
end)

RegisterNUICallback('banking:close', function(_, cb)
    closeBanking()
    nuiReply(cb, { ok = true })
end)

RegisterNUICallback('banking:getBootstrap', function(_, cb)
    nuiCallback('qb-banking:server:getBootstrap', nil, cb, false)
end)

RegisterNUICallback('banking:getAccounts', function(_, cb)
    nuiCallback('qb-banking:server:getAccounts', nil, cb, {})
end)

RegisterNUICallback('banking:getHistory', function(data, cb)
    nuiCallback('qb-banking:server:getHistory', data, cb, {})
end)

RegisterNUICallback('banking:getBills', function(_, cb)
    nuiCallback('qb-banking:server:getBills', nil, cb, {})
end)

RegisterNUICallback('banking:getWeeklySummary', function(data, cb)
    nuiCallback('qb-banking:server:getWeeklySummary', data, cb, { totalReceived = 0, totalUsed = 0 })
end)

RegisterNUICallback('banking:getStats', function(data, cb)
    nuiCallback('qb-banking:server:getStats', data, cb, { totalCount = 0, totalAmount = 0, transactionData = {} })
end)

RegisterNUICallback('banking:deleteHistory', function(_, cb)
    nuiCallback('qb-banking:server:deleteHistory', nil, cb, false)
end)

RegisterNUICallback('banking:payBill', function(data, cb)
    nuiCallback('qb-banking:server:payBill', data and data.id, cb, false)
end)

RegisterNUICallback('banking:payAllBills', function(_, cb)
    nuiCallback('qb-banking:server:payAllBills', nil, cb, false)
end)

RegisterNUICallback('banking:transferMoney', function(data, cb)
    nuiCallback('qb-banking:server:transferMoney', data, cb, { success = false, message = 'Transfer failed' })
end)

RegisterNUICallback('banking:createSharedAccount', function(data, cb)
    nuiCallback('qb-banking:server:createSharedAccount', data, cb, { success = false, message = 'Failed' })
end)

RegisterNUICallback('banking:deleteAccount', function(data, cb)
    lib.callback('qb-banking:server:deleteAccount', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.accountId)
end)

RegisterNUICallback('banking:withdrawFromAccount', function(data, cb)
    lib.callback('qb-banking:server:withdrawFromAccount', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.accountId, data and data.amount)
end)

RegisterNUICallback('banking:depositToAccount', function(data, cb)
    lib.callback('qb-banking:server:depositToAccount', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.accountId, data and data.amount)
end)

RegisterNUICallback('banking:addUserToAccount', function(data, cb)
    lib.callback('qb-banking:server:addUserToAccount', false, function(result)
        cb(result or { success = false, message = 'Failed' })
    end, data and data.accountId, data and data.userId)
end)

RegisterNUICallback('banking:removeUserFromAccount', function(data, cb)
    lib.callback('qb-banking:server:removeUserFromAccount', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.accountId, data and data.user)
end)

RegisterNUICallback('banking:renameAccount', function(data, cb)
    lib.callback('qb-banking:server:renameAccount', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.id, data and data.newName)
end)

RegisterNUICallback('banking:copyAccountNumber', function(data, cb)
    if data and data.accountNumber and lib and lib.setClipboard then
        lib.setClipboard(data.accountNumber)
    end
    nuiReply(cb, true)
end)

RegisterNUICallback('banking:atmWithdraw', function(data, cb)
    lib.callback('qb-banking:server:ATMwithdraw', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.amount)
end)

RegisterNUICallback('banking:atmDeposit', function(data, cb)
    lib.callback('qb-banking:server:ATMdeposit', false, function(ok)
        cb({ success = ok and true or false })
    end, data and data.amount)
end)

RegisterNUICallback('banking:playSound', function(data, cb)
    if data and data.sound then
        PlaySoundFrontend(-1, data.sound, data.soundSet or 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    end
    cb({ ok = true })
end)

RegisterNetEvent('qb-banking:client:open:bank', function()
    openBanking('bank')
end)

RegisterNetEvent('qb-banking:client:open:atm', function()
    playAtmAnim()
    openBanking('atm')
end)

RegisterNetEvent('qb-banking:client:resetOpenState', function()
    forceClose()
end)

local function resolveTarget()
    local choice = Config.Target or 'auto'
    if choice == 'qb-target' or choice == 'ox_target' then
        return choice
    end
    if resourceStarted('qb-target') then
        return 'qb-target'
    end
    if resourceStarted('ox_target') then
        return 'ox_target'
    end
    return nil
end

local function waitForTarget()
    for _ = 1, 50 do
        local target = resolveTarget()
        if target and resourceStarted(target) then
            return target
        end
        Wait(200)
    end
    return resolveTarget()
end

local function markersEnabled(target)
    local choice = Config.UseMarkers
    if choice == true then
        return true
    end
    if choice == false then
        return false
    end
    return target == nil
end

local function clearBlips()
    for i = 1, #bankBlips do
        if bankBlips[i] and DoesBlipExist(bankBlips[i]) then
            RemoveBlip(bankBlips[i])
        end
    end
    bankBlips = {}
end

local function clearTargets()
    if targetSystem == 'qb-target' and resourceStarted('qb-target') then
        for i = 1, #qbZoneNames do
            pcall(function()
                exports['qb-target']:RemoveZone(qbZoneNames[i])
            end)
        end
        pcall(function()
            exports['qb-target']:RemoveTargetModel(Config.ATM_Models)
        end)
    elseif targetSystem == 'ox_target' and resourceStarted('ox_target') then
        for i = 1, #oxZoneIds do
            pcall(function()
                exports.ox_target:removeZone(oxZoneIds[i])
            end)
        end
        pcall(function()
            exports.ox_target:removeModel(Config.ATM_Models, 'qb_banking_atm')
        end)
    end
    qbZoneNames = {}
    oxZoneIds = {}
    targetSystem = nil
end

local function setupBlips()
    clearBlips()
    local blipCfg = Config.BankLocations.blip
    for i = 1, #Config.BankLocations.coords do
        local coords = Config.BankLocations.coords[i]
        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, blipCfg.sprite)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, blipCfg.scale)
        SetBlipColour(blip, blipCfg.color)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(blipCfg.name)
        EndTextCommandSetBlipName(blip)
        bankBlips[#bankBlips + 1] = blip
    end
end

local function setupQbTarget()
    qbZoneNames = {}
    for i = 1, #Config.BankLocations.coords do
        local coords = Config.BankLocations.coords[i]
        local name = ('qb_banking_bank_%s'):format(i)
        pcall(function()
            exports['qb-target']:RemoveZone(name)
        end)
        exports['qb-target']:AddBoxZone(name, coords, 2.0, 2.0, {
            name = name,
            heading = 0,
            debugPoly = false,
            minZ = coords.z - 1.0,
            maxZ = coords.z + 1.0,
        }, {
            options = {
                {
                    type = 'client',
                    event = 'qb-banking:client:open:bank',
                    icon = Config.BankLocations.targetIcon,
                    label = Config.BankLocations.targetLabel,
                },
            },
            distance = 2.5,
        })
        qbZoneNames[#qbZoneNames + 1] = name
    end

    pcall(function()
        exports['qb-target']:RemoveTargetModel(Config.ATM_Models)
    end)
    exports['qb-target']:AddTargetModel(Config.ATM_Models, {
        options = {
            {
                type = 'client',
                event = 'qb-banking:client:open:atm',
                icon = Config.ATM_TargetIcon,
                label = Config.ATM_TargetLabel,
            },
        },
        distance = 2.0,
    })
end

local function setupOxTarget()
    oxZoneIds = {}
    for i = 1, #Config.BankLocations.coords do
        local coords = Config.BankLocations.coords[i]
        local id = exports.ox_target:addBoxZone({
            coords = coords,
            size = vec3(2.0, 2.0, 2.0),
            debug = false,
            options = {
                {
                    name = ('qb_banking_bank_%s'):format(i),
                    icon = Config.BankLocations.targetIcon,
                    label = Config.BankLocations.targetLabel,
                    onSelect = function()
                        TriggerEvent('qb-banking:client:open:bank')
                    end,
                },
            },
        })
        oxZoneIds[#oxZoneIds + 1] = id
    end

    pcall(function()
        exports.ox_target:removeModel(Config.ATM_Models, 'qb_banking_atm')
    end)
    exports.ox_target:addModel(Config.ATM_Models, {
        {
            name = 'qb_banking_atm',
            icon = Config.ATM_TargetIcon,
            label = Config.ATM_TargetLabel,
            distance = 2.0,
            onSelect = function()
                TriggerEvent('qb-banking:client:open:atm')
            end,
        },
    })
end

local function drawHelp(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function nearbyBank()
    local coords = GetEntityCoords(playerPed())
    local locations = Config.BankLocations and Config.BankLocations.coords or {}
    local closest, closestDist = nil, 15.0
    for i = 1, #locations do
        local dist = #(coords - locations[i])
        if dist <= closestDist then
            closest = locations[i]
            closestDist = dist
        end
    end
    return closest, closestDist
end

local function nearbyAtm()
    local coords = GetEntityCoords(playerPed())
    local maxDist = Config.ATMDistance or 2.5
    for i = 1, #atmHashes do
        local obj = GetClosestObjectOfType(coords.x, coords.y, coords.z, 15.0, atmHashes[i], false, false, false)
        if obj and obj ~= 0 then
            local objCoords = GetEntityCoords(obj)
            local dist = #(coords - objCoords)
            if dist <= 15.0 then
                return objCoords, dist, dist <= maxDist
            end
        end
    end
    return nil, nil, false
end

CreateThread(function()
    pcall(setupBlips)

    local target = waitForTarget()
    targetSystem = target
    useMarkers = markersEnabled(target)

    local ok, err = pcall(function()
        if target == 'ox_target' then
            setupOxTarget()
        elseif target == 'qb-target' then
            setupQbTarget()
        end
    end)
    if not ok then
        print(('[qb-banking] target setup failed: %s'):format(err))
        useMarkers = Config.UseMarkers ~= false
    end

    if not target and not useMarkers then
        print('[qb-banking] No qb-target/ox_target and markers are disabled. Set Config.UseMarkers = true or start a target resource.')
    elseif useMarkers and not target then
        print('[qb-banking] No target resource found. Using marker + E to open banks/ATMs.')
    end
end)

CreateThread(function()
    local interactKey = Config.InteractKey or 38
    while true do
        if not useMarkers or isOpen then
            Wait(500)
        else
            local bankCoords, bankDist = nearbyBank()
            local atmCoords, atmDist, atmInRange = nearbyAtm()
            local sleep = 500

            if bankCoords and bankDist <= 15.0 then
                sleep = 0
                DrawMarker(2, bankCoords.x, bankCoords.y, bankCoords.z + 0.15, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25, 0.25, 0.25, 0, 150, 0, 180, false, false, 2, true, nil, nil, false)
                if bankDist <= (Config.BankDistance or 4.0) then
                    drawHelp('Press ~INPUT_CONTEXT~ to access the bank')
                    if IsControlJustReleased(0, interactKey) then
                        openBanking('bank')
                    end
                end
            elseif atmCoords then
                sleep = 0
                DrawMarker(2, atmCoords.x, atmCoords.y, atmCoords.z + 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.2, 0.2, 0.2, 0, 150, 0, 180, false, false, 2, true, nil, nil, false)
                if atmInRange then
                    drawHelp('Press ~INPUT_CONTEXT~ to access the ATM')
                    if IsControlJustReleased(0, interactKey) then
                        playAtmAnim()
                        openBanking('atm')
                    end
                end
            end

            Wait(sleep)
        end
    end
end)

CreateThread(function()
    while true do
        if isOpen then
            DisableControlAction(0, 200, true)
            if IsDisabledControlJustReleased(0, 322) or IsDisabledControlJustReleased(0, 177) then
                closeBanking()
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    nuiReady = false
    isOpen = false
    currentSurface = nil
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    -- Don't SendNUIMessage here; the NUI is already tearing down and that hangs restart.
    pcall(dropFocus)
    pcall(clearTargets)
    pcall(clearBlips)
end)
