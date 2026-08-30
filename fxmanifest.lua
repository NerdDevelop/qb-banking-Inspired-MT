-- qb-banking | Author: Nerd Developer | nerd-developer.com | discord.gg/987WJwwGmV
-- Built for QBCore Framework (https://github.com/qbcore-framework/qb-core)

fx_version 'cerulean'
game 'gta5'

name 'qb-banking'
author 'Nerd Developer | discord.gg/987WJwwGmV | nerd-developer.com'
description 'Standalone QBCore banking (personal, ATM, shared, society)'
version '1.0.0'
lua54 'yes'
provide 'qb-banking'

ui_page 'web/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

files {
    'web/index.html',
    'web/index.css',
    'web/index.js',
}

dependencies {
    'ox_lib',
    'oxmysql',
    'qb-core',
}
