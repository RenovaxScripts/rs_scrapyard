local Sessions = {} -- [yardId] = { slots = { [slotIndex] = sessionData } }
local ActiveSlots = {} -- [slotId] = { owner = source, vehNet = netId }
local Slots = {} -- Slots[key] = { owner = src, vehNet = netId, started = false }
local Cooldowns = {}



local function dbg(...)
  if Config.Debug then
    print(('^3[rs_scrapyard:sv]^7 %s'):format(table.concat({...}, ' ')))
  end
end

local function ensureYard(yardId)
  Sessions[yardId] = Sessions[yardId] or { slots = {} }
  return Sessions[yardId]
end

local function isModelIn(list, modelHashOrName)
  for _, v in ipairs(list or {}) do
    if type(v) == 'string' then
      if GetHashKey(v) == modelHashOrName or v == modelHashOrName then return true end
    else
      if v == modelHashOrName then return true end
    end
  end
  return false
end

local function classIn(list, cls)
  for _, v in ipairs(list or {}) do
    if v == cls then return true end
  end
  return false
end

local function postDiscord(title, msg)
  if not Config.Discord.enabled or not Config.Discord.webhook or Config.Discord.webhook == '' then return end
  local payload = {
    username = Config.Discord.botName or 'Scrapyard',
    embeds = {{
      title = title,
      description = msg,
      color = Config.Discord.color or 16753920
    }}
  }
  PerformHttpRequest(Config.Discord.webhook, function() end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end

local function validateVehicleRules(src, veh)
  if veh == 0 or not DoesEntityExist(veh) then
    return false, Bridge.Locale('invalid_vehicle')
  end

  local model = GetEntityModel(veh)
  local cls = GetVehicleClass(veh)

  if Config.Restrictions.ModelWhitelist and #Config.Restrictions.ModelWhitelist > 0 then
    if not isModelIn(Config.Restrictions.ModelWhitelist, model) then
      return false, Bridge.Locale('invalid_vehicle')
    end
  end

  if isModelIn(Config.Restrictions.ModelBlacklist, model) then
    return false, Bridge.Locale('invalid_vehicle')
  end
  if classIn(Config.Restrictions.ClassBlacklist, cls) then
    return false, Bridge.Locale('invalid_vehicle')
  end

  local job = Bridge.GetJobName(src)
  if job and Config.Restrictions.JobBlacklist and #Config.Restrictions.JobBlacklist > 0 then
    for _, j in ipairs(Config.Restrictions.JobBlacklist) do
      if j == job then
        return false, Bridge.Locale('invalid_vehicle')
      end
    end
  end

  if Config.Restrictions.NoOccupants then
    for seat = -1, 6 do
      local ped = GetPedInVehicleSeat(veh, seat)
      if ped and ped ~= 0 then
        return false, Bridge.Locale('occupants')
      end
    end
  end

  return true
end

local function dropRewards(src, rewardList, labelPrefix)
  if not rewardList then return {} end
  local given = {}
  for _, r in ipairs(rewardList) do
    local chance = r.chance or 1.0
    if chance >= 1.0 or (math.random() <= chance) then
      local min = r.min or 1
      local max = r.max or min
      if max < min then max = min end
      local qty = math.random(min, max)
      if qty > 0 then
        Bridge.AddItem(src, r.item, qty)
        given[#given+1] = { item = r.item, qty = qty }
      end
    end
  end
  return given
end

local function canUseTool(src, toolKey)
  if not toolKey or toolKey == '' then return true end
  local tool = Config.Tools[toolKey]
  if not tool then return true end
  return Bridge.HasItem(src, tool.item, 1)
end

local function toolLabel(toolKey)
  local tool = Config.Tools[toolKey]
  return tool and tool.label or toolKey
end


RegisterNetEvent('scrapyard:server:requestSlot', function(yardId, vehNet)
    local src = source

    local yard
    for _, y in ipairs(Config.Yards) do
        if y.id == yardId then
            yard = y
            break
        end
    end

    if not yard then
        TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('scrapyard_not_found'), 'error')
        return
    end

    if Cooldowns[src] and Cooldowns[src] > os.time() then
        TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('wait_a_moment'), 'error')
        return
    end

    for slotId, slot in ipairs(yard.slots) do
        local key = yard.id .. '_' .. slotId

        if not Slots[key] then
            Slots[key] = {
                owner = src,
                vehNet = vehNet,
                started = false,
                time = os.time()
            }

            Cooldowns[src] = os.time() + Config.ReservationCooldownSeconds

            TriggerClientEvent('scrapyard:client:slotAssigned', src, {
                yardId = yard.id,
                slotId = slotId,
                coords = slot.coords,
                heading = slot.heading
            })

            dbg(('[SCRAPYARD] %s reserved slot %s'):format(src, key))
            return
        end
    end

    TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('no_vacancy'), 'error')
end)

RegisterNetEvent('scrapyard:server:vehicleParked', function(yardId, slotId)
    local src = source
    local key = yardId .. '_' .. slotId

    local slot = Slots[key]
    if not slot or slot.owner ~= src then return end

    slot.started = true

    local yard = ensureYard(yardId)
    yard.slots[slotId] = {
        owner = src,
        vehNetId = slot.vehNet,
        placed = true,
        placedAt = os.time(),
        parts = {},
        engine = {}
    }

    TriggerClientEvent('scrapyard:cl:placedOk', src, yardId, slotId, slot.vehNet)

    dbg('vehicle parked at', key)
end)

RegisterNetEvent('scrapyard:sv:cancelReservation', function(yardId)
  local src = source
  local yardCfg
  for _, y in ipairs(Config.Yards) do if y.id == yardId then yardCfg = y break end end
  if not yardCfg then return end

  local yard = ensureYard(yardId)
  for i = 1, #yardCfg.slots do
    local s = yard.slots[i]
    if s and s.owner == src then
      yard.slots[i] = nil
      TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('reservation_cleared'))
      dbg('cancelled reservation', yardId, i, src)
      return
    end
  end
end)

RegisterNetEvent('scrapyard:sv:placeVehicle', function(yardId, slotIndex, vehNetId)
  local src = source

  local yardCfg
  for _, y in ipairs(Config.Yards) do if y.id == yardId then yardCfg = y break end end
  if not yardCfg then return end

  local yard = ensureYard(yardId)
  local s = yard.slots[slotIndex]
  if not s or s.owner ~= src then
    TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('not_your_slot'), 'error')
    return
  end

  local veh = NetworkGetEntityFromNetworkId(vehNetId)
  if veh == 0 or not DoesEntityExist(veh) then
    TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('invalid_vehicle'), 'error')
    return
  end

  if Config.Restrictions.RequirePlayerAsDriver then
    local driver = GetPedInVehicleSeat(veh, -1)
    if driver ~= GetPlayerPed(src) then
      TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('must_be_driver'), 'error')
      return
    end
  end

  if Config.Restrictions.NoOccupants then
    for seat = -1, 6 do
      local ped = GetPedInVehicleSeat(veh, seat)
      if ped and ped ~= 0 then
        TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('occupants'), 'error')
        return
      end
    end
  end

  local ok, reason = validateVehicleRules(src, veh)
  if not ok then
    TriggerClientEvent('scrapyard:cl:notify', src, reason, 'error')
    return
  end

  s.vehNetId = vehNetId
  s.placed = true
  s.placedAt = os.time()

  Entity(veh).state.scrapyard_owner = src
  Entity(veh).state.scrapyard_slot = slotIndex
  Entity(veh).state.scrapyard_yard = yardId

  dbg('placed vehicle', yardId, slotIndex, 'vehNet=', vehNetId, 'owner=', src)
  TriggerClientEvent('scrapyard:cl:placedOk', src, yardId, slotIndex, vehNetId)
end)

RegisterNetEvent('scrapyard:sv:doPart', function(yardId, slotIndex, vehNetId, partKey, extra)
  local src = source

  local yardCfg
  for _, y in ipairs(Config.Yards) do if y.id == yardId then yardCfg = y break end end
  if not yardCfg then return end

  local yard = ensureYard(yardId)

  dbg('slotIndex:', slotIndex)
  dbg('slots:', json.encode(yard.slots))

  local s = yard.slots[slotIndex]
  if not s then
      TriggerClientEvent('scrapyard:cl:partDenied', src, 'bad_slot')
      dbg(('Invalid slotIndex %s for yard %s'):format(slotIndex, yardId))
      return
  end

  if Config.OnlyOwnerVehicles then
    if not s or s.owner ~= src or not s.placed then
      TriggerClientEvent('scrapyard:cl:partDenied', src, 'not_owner')
      return
    end
  end
  if s.vehNetId ~= vehNetId then
    TriggerClientEvent('scrapyard:cl:partDenied', src, 'bad_vehicle')
    return
  end

  if partKey:sub(1,6) == 'ENGINE' then
    local k = extra and extra.engineKey
    if not k then TriggerClientEvent('scrapyard:cl:partDenied', src, 'bad') return end
    if s.engine[k] then TriggerClientEvent('scrapyard:cl:partDenied', src, 'already') return end
  else
    if s.parts[partKey] then TriggerClientEvent('scrapyard:cl:partDenied', src, 'already') return end
  end

  local toolKey = extra and extra.toolKey
  if toolKey and toolKey ~= '' then
    if not canUseTool(src, toolKey) then
      TriggerClientEvent('scrapyard:cl:needTool', src, toolLabel(toolKey))
      TriggerClientEvent('scrapyard:cl:partDenied', src, 'tool')
      return
    end
  end

  if extra and extra.engineKey == 'Turbo' then
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if veh == 0 or not DoesEntityExist(veh) then
      TriggerClientEvent('scrapyard:cl:partDenied', src, 'bad_vehicle')
      return
    end
    local cls = GetVehicleClass(veh)
    local allowed = false
    for _, c in ipairs(Config.Turbo.AllowedClasses or {}) do
      if c == cls then allowed = true break end
    end
    if not allowed then
      TriggerClientEvent('scrapyard:cl:partDenied', src, 'not_allowed')
      return
    end
  end

  local given = {}

  if partKey == 'HOOD' then
    s.parts.HOOD = true
    given = dropRewards(src, Config.Rewards.Hood, 'HOOD')
    postDiscord('Hood removed', ('%s removed HOOD, got %s'):format(src, json.encode(given)))
  elseif partKey == 'TRUNK' then
    s.parts.TRUNK = true
    given = dropRewards(src, Config.Rewards.Trunk, 'TRUNK')
  elseif partKey:sub(1,4) == 'DOOR' then
    s.parts[partKey] = true
    given = dropRewards(src, Config.Rewards.Door, 'DOOR')
  elseif partKey:sub(1,5) == 'WHEEL' then
    s.parts[partKey] = true
    given = dropRewards(src, Config.Rewards.Wheel, 'WHEEL')
  elseif partKey == 'FINAL' then
    s.parts.FINAL = true
    given = dropRewards(src, Config.Rewards.Final, 'FINAL')
  elseif partKey:sub(1,6) == 'ENGINE' then
    local k = extra.engineKey
    s.engine[k] = true
    local rewards = Config.Rewards.Engine[k]
    if rewards then
      if k == 'Turbo' and Config.Turbo and Config.Turbo.ExtraChanceMultiplier and Config.Turbo.ExtraChanceMultiplier ~= 1.0 then
        local mutated = {}
        for i, r in ipairs(rewards) do
          mutated[i] = {
            item = r.item,
            min = r.min,
            max = r.max,
            chance = math.min(1.0, (r.chance or 1.0) * Config.Turbo.ExtraChanceMultiplier)
          }
        end
        given = dropRewards(src, mutated, 'ENGINE')
      else
        given = dropRewards(src, rewards, 'ENGINE')
      end
    end
  else
    TriggerClientEvent('scrapyard:cl:partDenied', src, 'bad')
    return
  end

  TriggerClientEvent('scrapyard:cl:partOk', src, partKey, extra, given)

  dbg((' %s did %s at %s/%s, rewards=%s'):format(src, partKey, yardId, slotIndex, json.encode(given)))
end)

RegisterNetEvent('scrapyard:sv:finalDelete', function(yardId, slotIndex, vehNetId)
    local src = source

    local yard = ensureYard(yardId)
    local s = yard.slots[slotIndex]
    if not s or s.owner ~= src or s.vehNetId ~= vehNetId then return end

    yard.slots[slotIndex] = nil

    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if veh ~= 0 and DoesEntityExist(veh) then
        DeleteEntity(veh)
    end
end)


RegisterNetEvent('scrapyard:sell:request', function()
    local src = source
    local xPlayer = src

    local total = 0
    local sold = {}

    for item, cfg in pairs(Config.SellShop.items) do
        local count = exports.ox_inventory:Search(src, 'count', item)

        if count > 0 then
            local removed = exports.ox_inventory:RemoveItem(src, item, count)

            if removed then
                local value = count * cfg.price
                total += value

                sold[#sold + 1] = {
                    item = item,
                    count = count,
                    price = value
                }
            end
        end
    end

    if total <= 0 then
        TriggerClientEvent('scrapyard:cl:notify', src, Bridge.Locale('nothing_to_sell'), 'error')
        return
    end

    exports.ox_inventory:AddItem(src, 'money', total)

    dbg(('[SCRAPYARD] %s sold scrap for $%s'):format(src, total))

    TriggerClientEvent('scrapyard:sell:result', src, sold, total)
end)




AddEventHandler('playerDropped', function()
  local src = source
  for _, yardCfg in ipairs(Config.Yards) do
    local yard = ensureYard(yardCfg.id)
    for i = 1, #yardCfg.slots do
      local s = yard.slots[i]
      if s and s.owner == src then
        local vehNet = s.vehNetId
        yard.slots[i] = nil
        dbg('player dropped, freed slot', yardCfg.id, i, src)

        if vehNet and vehNet ~= 0 then
          SetTimeout(Config.SlotTimeoutSeconds * 1000, function()
            local veh = NetworkGetEntityFromNetworkId(vehNet)
            if veh ~= 0 and DoesEntityExist(veh) then
              TriggerClientEvent('scrapyard:cl:deleteVehicle', src, vehNetId)
            end
          end)
        end
      end
    end
  end
end)


AddEventHandler('playerDropped', function()
    local src = source
    for k, v in pairs(Slots) do
        if v.owner == src then
            Slots[k] = nil
        end
    end
end)

CreateThread(function()
  Bridge.Detect()
end)
