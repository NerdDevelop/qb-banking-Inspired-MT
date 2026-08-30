--[[
    qb-banking
    Author: Nerd Developer
    https://nerd-developer.com | discord.gg/987WJwwGmV

    Built for QBCore Framework
    Copyright (C) QBCore Framework — https://github.com/qbcore-framework/qb-core
]]

Config = {}

-- Shown in the NUI header. Change this instead of editing HTML.
Config.BankName = 'Maze Bank'
Config.BankSub = 'Personal Banking · Los Santos'

-- Currency shown in the UI
Config.Currency = {
    lang = 'en',
    currency = 'USD',
    symbol = '$',
}

-- Target: 'auto' uses qb-target if started, otherwise ox_target.
-- If neither is running, banks/ATMs fall back to a world marker + E.
Config.Target = 'auto' -- 'auto' | 'qb-target' | 'ox_target'
Config.UseMarkers = 'auto' -- 'auto' | true | false
Config.InteractKey = 38 -- E / INPUT_CONTEXT

Config.WeeklySummaryDays = 7
Config.MaxSharedAccountsPerPlayer = 5
Config.MaxAccountUsers = 8
Config.MinTransferAmount = 1
Config.MaxTransferAmount = 5000000

-- Money actions must be used at a bank/ATM. Set false only for debugging.
Config.RequireProximity = true
Config.BankDistance = 4.0
Config.ATMDistance = 2.5

-- Copy job/shared balances from an older banking resource (qb-banking, qb-management, mt_banking).
-- Never changes player cash or personal bank in qb-core.
Config.ImportOldBankData = true

-- Default = normal QBCore cash. Set enabled = true to use an inventory item instead
Config.CashItem = {
    enabled = false,
    name = 'cashroll',
    valueFrom = 'count', -- 'count' or 'worth' (item.info.worth)
    worthPerItem = 1,
}

-- Police fines from qb-police metadata, paid into society account
Config.PoliceFines = {
    enabled = true,
    job = 'police',
    billId = -1,
    description = 'Police Fine',
}

Config.BankLocations = {
    coords = {
        vector3(149.05, -1041.3, 29.37),
        vector3(313.32, -280.03, 54.17),
        vector3(-351.94, -50.72, 49.04),
        vector3(-1212.68, -331.83, 37.78),
        vector3(-2961.67, 482.31, 15.7),
        vector3(1175.64, 2707.71, 38.09),
        vector3(247.65, 223.87, 106.29),
        vector3(-111.98, 6470.56, 31.63),
    },
    blip = {
        name = 'Bank',
        sprite = 108,
        color = 2,
        scale = 0.55,
    },
    targetLabel = 'Access Bank',
    targetIcon = 'fas fa-credit-card',
}

Config.PresetATM_Amounts = {
    amounts = { 100, 500, 1000, 2000, 5000, 10000 },
    grid = 3,
}

Config.ATM_Animation = {
    dict = 'anim@amb@prop_human_atm@interior@male@enter',
    name = 'enter',
    flag = 49,
}

Config.ATM_Models = {
    'prop_atm_01',
    'prop_atm_02',
    'prop_atm_03',
    'prop_fleeca_atm',
}

Config.ATM_TargetLabel = 'Access ATM'
Config.ATM_TargetIcon = 'fas fa-money-bill'

-- Jobs / gangs that get a society account. Add your server jobs here.
-- Default list matches stock qb-core jobs + common gangs.
Config.SocietyAccounts = {
    'police',
    'bcso',
    'sasp',
    'ambulance',
    'mechanic',
    'cardealer',
    'realestate',
    'taxi',
    'tow',
    'bus',
    'garbage',
    'reporter',
    'trucker',
    'vineyard',
    'hotdog',
    'judge',
    'lawyer',
    'vibe',
    'ballas',
    'families',
    'vagos',
    'lostmc',
    'cartel',
    'triads',
}

Config.SocietyHolderNames = {
    police = 'Los Santos Police Department',
    bcso = 'Blaine County Sheriff Office',
    sasp = 'San Andreas State Police',
    ambulance = 'Pillbox Medical Center',
    mechanic = 'LS Customs',
    cardealer = 'Premium Deluxe Motorsport',
    realestate = 'Dynasty 8',
    taxi = 'Downtown Cab Co.',
    tow = 'Tow Services',
    bus = 'Bus Lines',
    garbage = 'Sanitation Department',
    reporter = 'Weazel News',
    trucker = 'Hao Airlines Logistics',
    vineyard = 'Vineyard Co.',
    hotdog = 'Hot Dog Stand',
    judge = 'San Andreas Judiciary',
    lawyer = 'Public Defender',
    vibe = 'Vibe Media',
    ballas = 'The Ballas',
    families = 'The Families',
    vagos = 'Los Santos Vagos',
    lostmc = 'The Lost MC',
    cartel = 'The Cartel',
    triads = 'The Triads',
}
