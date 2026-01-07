Bridge = Bridge or {}
Bridge.Framework = nil
Bridge.Target = nil
Bridge.Inv = nil
Bridge.HasOxLib = false

local function dbg(...)
  if Config.Debug then
    print(('^3[scrapyard]^7 %s'):format(table.concat({...}, ' ')))
  end
end

local function resStarted(name)
  return GetResourceState(name) == 'started'
end

function Bridge.Locale(key, ...)
  local lang = Locales[Config.Locale] or Locales['cs'] or {}
  local str = lang[key] or key
  if select('#', ...) > 0 then
    return string.format(str, ...)
  end
  return str
end

function Bridge.Detect()
  -- ox_lib
  Bridge.HasOxLib = resStarted('ox_lib')

  -- Framework
  if Config.Framework == 'esx' then
    Bridge.Framework = 'esx'
  elseif Config.Framework == 'qb' then
    Bridge.Framework = 'qb'
  else
    if resStarted('es_extended') then Bridge.Framework = 'esx' end
    if resStarted('qb-core') then Bridge.Framework = 'qb' end
  end

  -- Target
  if Config.Target == 'ox_target' then
    Bridge.Target = 'ox_target'
  elseif Config.Target == 'qb-target' then
    Bridge.Target = 'qb-target'
  else
    if resStarted('ox_target') then Bridge.Target = 'ox_target' end
    if not Bridge.Target and resStarted('qb-target') then Bridge.Target = 'qb-target' end
  end

  -- Inventory
  if Config.Inventory == 'ox_inventory' then
    Bridge.Inv = 'ox_inventory'
  elseif Config.Inventory == 'qb-inventory' then
    Bridge.Inv = 'qb-inventory'
  elseif Config.Inventory == 'esx' then
    Bridge.Inv = 'esx'
  else
    if resStarted('ox_inventory') then Bridge.Inv = 'ox_inventory'
    elseif resStarted('qb-inventory') then Bridge.Inv = 'qb-inventory'
    elseif Bridge.Framework == 'esx' then Bridge.Inv = 'esx'
    elseif Bridge.Framework == 'qb' then Bridge.Inv = 'qb-inventory'
    end
  end

  dbg('Detected framework=', tostring(Bridge.Framework), 'target=', tostring(Bridge.Target), 'inv=', tostring(Bridge.Inv), 'ox_lib=', tostring(Bridge.HasOxLib))
end

-- ===== Framework getters (server) =====
if IsDuplicityVersion() then
  local ESX, QBCore

  function Bridge.GetPlayer(src)
    if Bridge.Framework == 'esx' then
      ESX = ESX or exports['es_extended']:getSharedObject()
      return ESX.GetPlayerFromId(src), 'esx'
    elseif Bridge.Framework == 'qb' then
      QBCore = QBCore or exports['qb-core']:GetCoreObject()
      return QBCore.Functions.GetPlayer(src), 'qb'
    end
    return nil, 'none'
  end

  function Bridge.GetIdentifier(src)
    local p, fw = Bridge.GetPlayer(src)
    if not p then return nil end
    if fw == 'esx' then return p.identifier end
    if fw == 'qb' then return p.PlayerData.citizenid end
    return nil
  end

  function Bridge.GetJobName(src)
    local p, fw = Bridge.GetPlayer(src)
    if not p then return nil end
    if fw == 'esx' then return p.getJob().name end
    if fw == 'qb' then return p.PlayerData.job and p.PlayerData.job.name or nil end
    return nil
  end

  function Bridge.HasItem(src, item, amount)
    amount = amount or 1
    local p, fw = Bridge.GetPlayer(src)
    if not p then return false end

    if Bridge.Inv == 'ox_inventory' then
      local count = exports.ox_inventory:Search(src, 'count', item) or 0
      return count >= amount
    end

    if fw == 'qb' then
      local it = p.Functions.GetItemByName(item)
      return it and (it.amount or 0) >= amount
    elseif fw == 'esx' then
      local it = p.getInventoryItem(item)
      return it and (it.count or 0) >= amount
    end

    return false
  end

  function Bridge.AddItem(src, item, amount, metadata)
    amount = amount or 1
    local p, fw = Bridge.GetPlayer(src)
    if not p then return false end

    if Bridge.Inv == 'ox_inventory' then
      return exports.ox_inventory:AddItem(src, item, amount, metadata)
    end

    if fw == 'qb' then
      local ok = p.Functions.AddItem(item, amount, false, metadata)
      if ok then TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add') end
      return ok
    elseif fw == 'esx' then
      p.addInventoryItem(item, amount)
      return true
    end

    return false
  end
else
  -- ===== Client helpers =====
  local ESX, QBCore

  function Bridge.ClientInit()
    if Bridge.Framework == 'esx' then
      ESX = exports['es_extended']:getSharedObject()
    elseif Bridge.Framework == 'qb' then
      QBCore = exports['qb-core']:GetCoreObject()
    end
  end

  function Bridge.Notify(msg, ntype)
    ntype = ntype or 'inform'

    if Config.NotifyProgress == 'auto' and Bridge.HasOxLib and lib and lib.notify then
      lib.notify({ description = msg, type = (ntype == 'error' and 'error' or 'inform') })
      return
    end

    if Bridge.Framework == 'qb' and QBCore and QBCore.Functions and QBCore.Functions.Notify then
      QBCore.Functions.Notify(msg, ntype)
      return
    end

    if Bridge.Framework == 'esx' and ESX and ESX.ShowNotification then
      ESX.ShowNotification(msg)
      return
    end

    print('[scrapyard] ' .. msg)
  end

  function Bridge.PlaySound()
    if not Config.UseSounds then return end
    PlaySoundFrontend(-1, Config.SoundName, Config.SoundSet, true)
  end

  function Bridge.Progress(label, duration, anim)
    if Config.NotifyProgress == 'auto' and Bridge.HasOxLib and lib and lib.progressBar then
      local opts = {
        duration = duration,
        label = label,
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
      }
      if anim and anim.dict and anim.clip then
        opts.anim = { dict = anim.dict, clip = anim.clip }
      end
      return lib.progressBar(opts)
    end

    -- QB native if exists
    if Bridge.Framework == 'qb' and QBCore and QBCore.Functions and QBCore.Functions.Progressbar then
      local done = false
      local ok = false
      QBCore.Functions.Progressbar('scrapyard_action', label, duration, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true
      }, anim and { animDict = anim.dict, anim = anim.clip, flags = 49 } or {}, {}, {}, function()
        ok = true; done = true
      end, function()
        ok = false; done = true
      end)
      while not done do Wait(50) end
      return ok
    end

    -- ESX / generic fallback (no real bar, only lock + wait)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    if anim and anim.dict and anim.clip then
      RequestAnimDict(anim.dict)
      while not HasAnimDictLoaded(anim.dict) do Wait(10) end
      TaskPlayAnim(ped, anim.dict, anim.clip, 2.0, 2.0, -1, 49, 0, false, false, false)
    end

    Bridge.Notify(label)
    local start = GetGameTimer()
    while (GetGameTimer() - start) < duration do
      DisableControlAction(0, 24, true)
      DisableControlAction(0, 25, true)
      DisableControlAction(0, 21, true)
      DisableControlAction(0, 22, true)
      DisableControlAction(0, 23, true)
      DisableControlAction(0, 75, true)
      Wait(0)
      if IsControlJustPressed(0, 177) then -- BACKSPACE cancel
        ClearPedTasks(ped)
        FreezeEntityPosition(ped, false)
        return false
      end
    end

    ClearPedTasks(ped)
    FreezeEntityPosition(ped, false)
    return true
  end


  function Bridge.ShowHelp(text)
    -- ox_lib
    if lib and lib.showTextUI then
        lib.showTextUI(text, {
            position = "left-center"
        })
        return
    end

    -- ESX
    if Bridge.Framework == 'esx' and ESX and ESX.ShowHelpNotification then
        ESX.ShowHelpNotification(text)
        return
    end

    -- QB
    if Bridge.Framework == 'qb' and exports['qb-core'] then
        exports['qb-core']:DrawText(text, 'left')
        return
    end

    -- fallback
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

function Bridge.HideHelp()
    if lib and lib.hideTextUI then
        lib.hideTextUI()
        return
    end

    if Bridge.Framework == 'qb' and exports['qb-core'] then
        exports['qb-core']:HideText()
    end
end

  -- Targets wrapper
  function Bridge.AddEntityTarget(entity, options, distance)
    distance = distance or 2.0

    if Bridge.Target == 'ox_target' and exports.ox_target then
      exports.ox_target:addLocalEntity(entity, options)
      return true
    end

    if Bridge.Target == 'qb-target' and exports['qb-target'] then
      exports['qb-target']:AddTargetEntity(entity, {
        options = options,
        distance = distance
      })
      return true
    end

    return false
  end

  function Bridge.RemoveEntityTarget(entity)
    if Bridge.Target == 'ox_target' and exports.ox_target then
      exports.ox_target:removeLocalEntity(entity)
    elseif Bridge.Target == 'qb-target' and exports['qb-target'] then
      exports['qb-target']:RemoveTargetEntity(entity)
    end
  end
end
