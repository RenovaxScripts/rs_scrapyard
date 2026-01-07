fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Renovax Scripts | NoBody.exe'
description '[FREE] Scrapyard script'
version '1.0.0'

shared_scripts {
  '@ox_lib/init.lua',
  'config.lua',
  'locales/*.lua'
}

client_scripts {
  'bridge.lua',
  'client.lua'
}

server_scripts {
  'bridge.lua',
  'server.lua'
}
