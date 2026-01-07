local State = {
  currentYard = nil,
  reserved = nil, -- { yardId, slotIndex, slotData }
  placed = nil,   -- { veh, vehNetId, slotIndex, yardId }
  targetsSpawned = false,
  liftProp = nil,
  blips = {},
  slotBlip = nil,
}

State.engine = {
    hoodRemoved = false,
    removed = {}, -- [engineKey] = true
    target = false,
    menuOpen = false
}


local function dbg(...)
  if Config.Debug then
    print(('^2[scrapyard:cl]^7 %s'):format(table.concat({...}, ' ')))
  end
end

local function L(k, ...)
  return Bridge.Locale(k, ...)
end

local function dist(a, b)
  return #(a - b)
end

local function loadModel(model)
  local hash = type(model) == 'number' and model or GetHashKey(model)
  RequestModel(hash)
  while not HasModelLoaded(hash) do Wait(10) end
  return hash
end

local function spawnNPC(npcCfg)
  local hash = loadModel(npcCfg.model)
  local ped = CreatePed(0, hash, npcCfg.coords.x, npcCfg.coords.y, npcCfg.coords.z - 1.0, npcCfg.coords.w, false, true)
  SetEntityAsMissionEntity(ped, true, true)
  SetBlockingOfNonTemporaryEvents(ped, true)
  SetPedCanRagdoll(ped, false)
  FreezeEntityPosition(ped, true)
  if npcCfg.scenario and npcCfg.scenario ~= '' then
    TaskStartScenarioInPlace(ped, npcCfg.scenario, 0, true)
  end
  return ped
end

local function ensureBlipForYard(y)
  if not y.blip or not y.blip.enabled then return end
  local b = AddBlipForCoord(y.npc.coords.x, y.npc.coords.y, y.npc.coords.z)
  SetBlipSprite(b, y.blip.sprite or 318)
  SetBlipColour(b, y.blip.color or 47)
  SetBlipScale(b, y.blip.scale or 0.85)
  SetBlipAsShortRange(b, true)
  BeginTextCommandSetBlipName('STRING')
  AddTextComponentString(y.blip.name or y.label or 'Scrapyard')
  EndTextCommandSetBlipName(b)
  State.blips[y.id] = b
end

local function ensureControl(entity, timeout)
    if NetworkHasControlOfEntity(entity) then return true end

    NetworkRequestControlOfEntity(entity)
    local start = GetGameTimer()

    while not NetworkHasControlOfEntity(entity) do
        Wait(0)
        NetworkRequestControlOfEntity(entity)

        if GetGameTimer() - start > (timeout or 1000) then
            return false
        end
    end

    return true
end

local function removeSlotBlip()
  if State.slotBlip then
    RemoveBlip(State.slotBlip)
    State.slotBlip = nil
  end
end

local function isEngineFinished()
    for _, it in ipairs(Config.EngineItems) do
        if not State.engine.removed[it.key] then
            return false
        end
    end
    return true
end

local function refreshEngineTarget(veh)
    exports.ox_target:removeLocalEntity(veh, 'scrapyard_engine')

    if not State.engine.hoodRemoved then
        State.engine.target = false
        return
    end

    if isEngineFinished() then
        State.engine.target = false
        return
    end

    exports.ox_target:addLocalEntity(veh, {
        {
            name = 'scrapyard_engine',
            label = Bridge.Locale('act_hood'),
            icon = 'fa-solid fa-gears',
            bones = 'overheat',
            distance = 2.0,
            canInteract = function()
                return not State.engine.menuOpen
            end,
            onSelect = function()
                openEngineMenu(veh)
            end
        }
    })

    State.engine.target = true
end


local function drawMarkerAt(coords)
  if not Config.Marker.enabled then return end
  DrawMarker(
    Config.Marker.type,
    coords.x, coords.y, coords.z + 0.15,
    0.0, 0.0, 0.0,
    0.0, 0.0, 0.0,
    Config.Marker.scale.x, Config.Marker.scale.y, Config.Marker.scale.z,
    60, 200, 90, 160,
    false, true, 2, false, nil, nil, false
  )
end

local function helpText(msg)
  BeginTextCommandDisplayHelp('STRING')
  AddTextComponentSubstringPlayerName(msg)
  EndTextCommandDisplayHelp(0, false, true, 0)
end

local function randTime(t)
    if not t then
        dbg('[SCRAPYARD][ERROR] Missing timing config')
        return 5000
    end
    return math.random(t.min or 3000, t.max or 6000)
end

local function getPlayerVehicle()
  local ped = PlayerPedId()
  if IsPedInAnyVehicle(ped, false) then
    return GetVehiclePedIsIn(ped, false)
  end
  return 0
end


local function cleanupLiftProp()
  if State.liftProp and DoesEntityExist(State.liftProp) then
    DeleteEntity(State.liftProp)
  end
  State.liftProp = nil
end

function removeDoor(veh, doorIndex)
    if not DoesEntityExist(veh) then return end
    if not ensureControl(veh) then return end

    SetVehicleDoorOpen(veh, doorIndex, false, true)
    Wait(150)
    SetVehicleDoorBroken(veh, doorIndex, true)
end


function removeWheel(veh, wheelIndex)
  if not DoesEntityExist(veh) then return end
  if not ensureControl(veh) then return end

  SetVehicleTyreBurst(veh, wheelIndex, true, 1000.0)

  SetVehicleTyreBurst(veh, wheelIndex, true, 1000.0)
  SetVehicleWheelHealth(veh, wheelIndex, 0.0)
  SetVehicleSuspensionHeight(veh, -0.05)
end


local function randTime(t)
    if not t then
        dbg('[SCRAPYARD][ERROR] Missing timing config')
        return 5000
    end
    return math.random(t.min or 3000, t.max or 6000)
end

function doPartWithProgress(partKey, timingKey, toolKey, extra)
    if not State.placed then return end

    local veh = State.placed.veh
    if not veh or not DoesEntityExist(veh) then return end

    local timing = Config.Timings[timingKey]
    if not timing then
        dbg('[SCRAPYARD][ERROR] Invalid timingKey:', timingKey)
        return
    end

    local duration = randTime(timing)

    local ok = Bridge.Progress(L('doing'), duration, timing.anim)

    dbg('CLIENT slotIndex:', State.placed.slotIndex)

    TriggerServerEvent(
        'scrapyard:sv:doPart',
        State.placed.yardId,
        State.placed.slotIndex,
        State.placed.vehNetId,
        partKey,
        {
            toolKey = toolKey or '',
            engineKey = extra and extra.engineKey
        }
    )
end

function openEngineMenu(veh)
    if State.engine.menuOpen then return end
    State.engine.menuOpen = true

    local options = {}

    for _, it in ipairs(Config.EngineItems) do
        options[#options + 1] = {
            title = it.label,
            description = State.engine.removed[it.key] and Bridge.Locale('already_removed') or Bridge.Locale('cut_out'),
            disabled = State.engine.removed[it.key],
            onSelect = function()
                State.engine.menuOpen = false
                doPartWithProgress(
                    'ENGINE_' .. it.key,
                    'EngineItem',
                    it.tool,
                    { engineKey = it.key }
                )
            end
        }
    end

    lib.registerContext({
        id = 'scrapyard_engine_menu',
        title = Bridge.Locale('engine_menu'),
        options = options,
        onExit = function()
            State.engine.menuOpen = false
        end
    })

    lib.showContext('scrapyard_engine_menu')
end


local function AddWheelTargets(vehicle)
    local wheels = {
        { bone = 'wheel_lf', key = 'WHEEL_LF', label = Bridge.Locale('act_wheel_1') },
        { bone = 'wheel_rf', key = 'WHEEL_RF', label = Bridge.Locale('act_wheel_2') },
        { bone = 'wheel_lr', key = 'WHEEL_LR', label = Bridge.Locale('act_wheel_3') },
        { bone = 'wheel_rr', key = 'WHEEL_RR', label = Bridge.Locale('act_wheel_4') },
    }

    for _, w in ipairs(wheels) do
        if GetEntityBoneIndexByName(vehicle, w.bone) ~= -1 then
            exports.ox_target:addLocalEntity(vehicle, {
                {
                    name = w.key,
                    label = w.label,
                    icon = 'fa-solid fa-circle',
                    bones = { w.bone },
                    distance = 1.5,
                    onSelect = function()
                        doPartWithProgress(w.key, 'Wheel', 'toolbox')
                    end
                }
            })
        end
    end
end


local function AddBodyTargets(vehicle)
    exports.ox_target:addLocalEntity(vehicle, {
        {
            name = 'HOOD',
            label = Bridge.Locale('act_hood'),
            icon = 'fa-solid fa-toolbox',
            bones = 'overheat',
            distance = 1.8,
            onSelect = function()
                doPartWithProgress('HOOD', 'Hood', 'wrench')
            end
        },
        {
            name = 'TRUNK',
            label = Bridge.Locale('act_trunk'),
            icon = 'fa-solid fa-toolbox',
            bones = { 'boot' },
            distance = 1.8,
            onSelect = function()
                doPartWithProgress('TRUNK', 'Trunk', 'wrench')
            end
        }
    })
end


local function AddDoorTargets(vehicle)
    local doors = {
        { bone = 'door_dside_f', key = 'DOOR_LF', label = Bridge.Locale('act_door_fl') },
        { bone = 'door_pside_f', key = 'DOOR_RF', label = Bridge.Locale('act_door_fr') },
        { bone = 'door_dside_r', key = 'DOOR_LR', label = Bridge.Locale('act_door_rl') },
        { bone = 'door_pside_r', key = 'DOOR_RR', label = Bridge.Locale('act_door_rr') },
    }

    for _, d in ipairs(doors) do
        if GetEntityBoneIndexByName(vehicle, d.bone) ~= -1 then
            exports.ox_target:addLocalEntity(vehicle, {
                {
                    name = d.key,
                    label = d.label,
                    icon = 'fa-solid fa-door-open',
                    bones = { d.bone },
                    distance = 1.6,
                    onSelect = function()
                        doPartWithProgress(d.key, 'Door', 'wrench')
                    end
                }
            })
        end
    end
end

local function AddFinalTarget(vehicle)
    exports.ox_target:addLocalEntity(vehicle, {
        {
            label = Bridge.Locale('act_vehicle'),
            icon = 'fa-solid fa-trash',
            distance = 2.5,
            onSelect = function()
                doPartWithProgress('FINAL', 'ScrapFinal', 'toolbox')
            end
        }
    })
end

local function removeAllVehicleTargets()
    if State.placed and State.placed.veh then
        exports.ox_target:removeLocalEntity(State.placed.veh)
    end

    State.targetsSpawned = false
    State.engineTargetExists = false
    State.engineMenuOpen = false
end

-- ===== Events from server =====
RegisterNetEvent('scrapyard:cl:notify', function(msg, ntype)
  Bridge.Notify(msg, ntype)
end)



RegisterNetEvent('scrapyard:client:slotAssigned', function(data)
    LocalPlayer.state.scrapyard = data

    SetNewWaypoint(data.coords.x, data.coords.y)
    Bridge.Notify((Bridge.Locale('free_slot')):format(data.slotId), 'success')

    CreateThread(function()
        while LocalPlayer.state.scrapyard do
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)

            DrawMarker(
                1,
                data.coords.x, data.coords.y, data.coords.z - 1.0,
                0.0, 0.0, 0.0,
                0.0, 0.0, 0.0,
                3.0, 3.0, 1.0,
                0, 200, 0, 150,
                false, true, 2
            )

            if #(pos - data.coords) < 3.0 then
                if Bridge.HasOxLib and lib and lib.showTextUI then
                    lib.showTextUI(Bridge.Locale('park_vehicle'))
                else
                    helpText(Bridge.Locale('park_vehicle'))
                end

                if IsControlJustReleased(0, 38) then
                    TriggerEvent('scrapyard:client:parkVehicle')
                end
            else
                if Bridge.HasOxLib and lib and lib.hideTextUI then
                    lib.hideTextUI()
                end
            end
            Wait(0)
        end
    end)
end)


RegisterNetEvent('scrapyard:client:parkVehicle', function()
    local data = LocalPlayer.state.scrapyard
    if not data then return end

    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then
        Bridge.Notify(Bridge.Locale('must_be_in_the_vehicle'), 'error')
        return
    end

    TaskLeaveVehicle(ped, veh, 0)
    Wait(1200)

    if not ensureControl(veh, 2000) then return end

    SetEntityAsMissionEntity(veh, true, true)

    SetVehicleEngineOn(veh, false, true, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleHandbrake(veh, true)

    SetEntityCoordsNoOffset(veh, data.coords.x, data.coords.y, data.coords.z, false, false, false)

    FreezeEntityPosition(veh, true)
    SetEntityCollision(veh, true, true)

    CreateThread(function()
        local z = data.coords.z
        for i = 1, 20 do
            z += 0.05
            SetEntityCoords(veh, data.coords.x, data.coords.y, z)
            Wait(40)
        end
    end)

    TriggerServerEvent('scrapyard:server:vehicleParked', data.yardId, data.slotId)

    Bridge.Notify(Bridge.Locale('start_disassembling'), 'success')

    if Bridge.HasOxLib and lib and lib.hideTextUI then
        lib.hideTextUI()
    end

    LocalPlayer.state.scrapyard = nil
end)


RegisterNetEvent('scrapyard:cl:placedOk', function(yardId, slotIndex, vehNetId)
    local veh = NetToVeh(vehNetId)
    dbg('[SCRAPYARD][CLIENT] placedOk', veh, vehNetId)

    State.placed = {
        yardId = yardId,
        slotIndex = slotIndex,
        vehNetId = vehNetId,
        veh = veh
    }

    State.engine = {
        hoodRemoved = false,
        removed = {},
        target = false,
        menuOpen = false
    }


    Wait(500)

    exports.ox_target:removeLocalEntity(veh)

    AddWheelTargets(veh)
    AddDoorTargets(veh)
    AddBodyTargets(veh)
    AddFinalTarget(veh)
    refreshEngineTarget(veh)
end)


RegisterNetEvent('scrapyard:cl:needTool', function(toolLabel)
  Bridge.Notify(L('need_tool', toolLabel), 'error')
  Bridge.PlaySound()
end)

RegisterNetEvent('scrapyard:cl:partDenied', function(reason)
  if reason == 'already' then
    Bridge.Notify(L('already_done'), 'error')
  elseif reason == 'not_allowed' then
    Bridge.Notify(L('already_done'), 'error')
  else
    Bridge.Notify(L('cancelled'), 'error')
  end
end)

RegisterNetEvent('scrapyard:cl:cleanupVehicle', function(vehNetId)
    local veh = NetToVeh(vehNetId)
    if veh == 0 or not DoesEntityExist(veh) then return end

    exports.ox_target:removeLocalEntity(veh)

    SetEntityAsMissionEntity(veh, true, true)
end)




RegisterNetEvent('scrapyard:cl:partOk', function(partKey, extra, given)
    if not State.placed or not State.placed.veh then return end
    local veh = State.placed.veh

    -- ===== ENGINE PARTS =====
    if extra and extra.engineKey then
        State.engine.removed[extra.engineKey] = true
        refreshEngineTarget(veh)
    end

    -- ===== HOOD =====
    if partKey == 'HOOD' then
        removeDoor(veh, 4)
        State.engine.hoodRemoved = true
        refreshEngineTarget(veh)
        exports.ox_target:removeLocalEntity(veh, 'HOOD')
    elseif partKey == 'TRUNK' then
        removeDoor(veh, 5)
        exports.ox_target:removeLocalEntity(veh, 'TRUNK')

    -- ===== DOORS =====
    elseif partKey == 'DOOR_LF' then
        removeDoor(veh, 0)
        exports.ox_target:removeLocalEntity(veh, 'DOOR_LF')
    elseif partKey == 'DOOR_RF' then
        removeDoor(veh, 1)
        exports.ox_target:removeLocalEntity(veh, 'DOOR_RF')
    elseif partKey == 'DOOR_LR' then
        removeDoor(veh, 2)
        exports.ox_target:removeLocalEntity(veh, 'DOOR_LR')
    elseif partKey == 'DOOR_RR' then
        removeDoor(veh, 3)
        exports.ox_target:removeLocalEntity(veh, 'DOOR_RR')

    -- ===== WHEELS =====
    elseif partKey == 'WHEEL_LF' then
        removeWheel(veh, 0)
        exports.ox_target:removeLocalEntity(veh, 'WHEEL_LF')
    elseif partKey == 'WHEEL_RF' then
        removeWheel(veh, 1)
        exports.ox_target:removeLocalEntity(veh, 'WHEEL_RF')
    elseif partKey == 'WHEEL_LR' then
        removeWheel(veh, 4)
        exports.ox_target:removeLocalEntity(veh, 'WHEEL_LR')
    elseif partKey == 'WHEEL_RR' then
        removeWheel(veh, 5)
        exports.ox_target:removeLocalEntity(veh, 'WHEEL_RR')
    end

    -- ===== FINAL SCRAP =====
    if partKey == 'FINAL' then
        local data = State.placed
        if not data then return end

        removeAllVehicleTargets()

        TriggerServerEvent(
            'scrapyard:sv:finalDelete',
            data.yardId,
            data.slotIndex,
            data.vehNetId
        )

        State.placed = nil
    end


    -- ===== REWARDS =====
    if given and #given > 0 then
        for _, g in ipairs(given) do
            Bridge.Notify(L('reward', g.qty, g.item))
        end
    end
end)


local function openNpcMenu(yard)
  local veh = getPlayerVehicle()
  local vehNetId = veh ~= 0 and VehToNet(veh) or 0

  local function askSlot()
    if veh == 0 then
      Bridge.Notify(L('no_vehicle'), 'error')
      return
    end

    TriggerServerEvent('scrapyard:server:requestSlot', yard.id, vehNetId)
  end

  local function estimate()
    if veh == 0 then
      Bridge.Notify(L('no_vehicle'), 'error')
      return
    end
    local cls = GetVehicleClass(veh)
    local cfg = Config.EstimateByClass.perClass[cls]
    local mn, mx = Config.EstimateByClass.defaultMin, Config.EstimateByClass.defaultMax
    if cfg then mn, mx = cfg[1], cfg[2] end
    Bridge.Notify(L('estimate_msg', mn, mx))
  end

  local function cancel()
    TriggerServerEvent('scrapyard:sv:cancelReservation', yard.id)
    removeSlotBlip()
    State.reserved = nil
  end

  if Bridge.HasOxLib and lib and lib.registerContext then
    local id = 'scrapyard_npc_' .. yard.id
    lib.registerContext({
      id = id,
      title = yard.label or L('npc_title'),
      options = {
        { title = L('npc_ask_slot'), icon = 'car', onSelect = askSlot },
        { title = L('npc_estimate'), icon = 'dollar-sign', onSelect = estimate },
        { title = L('npc_cancel'), icon = 'ban', onSelect = cancel },
      }
    })
    lib.showContext(id)
    return
  end

  Bridge.Notify(('%s\n1) %s\n2) %s\n3) %s'):format(
    yard.label or L('npc_title'),
    L('npc_ask_slot'),
    L('npc_estimate'),
    L('npc_cancel')
  ))
  Bridge.Notify('Fallback menu: zmáčkni 1/2/3 na klávesnici.')

  CreateThread(function()
    local timeout = GetGameTimer() + 6000
    while GetGameTimer() < timeout do
      Wait(0)
      if IsControlJustPressed(0, 157) then askSlot(); return end 
      if IsControlJustPressed(0, 158) then estimate(); return end 
      if IsControlJustPressed(0, 160) then cancel(); return end 
    end
  end)
end

local function tryPlaceAtSlot(yard, slotIndex, slotData)
  local ped = PlayerPedId()
  local veh = getPlayerVehicle()
  if veh ~= 0 then
    Bridge.Notify(L('must_exit_vehicle'), 'error')
    return
  end

  local p = GetEntityCoords(ped)
  local closestVeh = GetClosestVehicle(p.x, p.y, p.z, 6.5, 0, 71)
  if closestVeh == 0 then
    Bridge.Notify(L('no_vehicle'), 'error')
    return
  end

  Bridge.Notify(L('placing'))
  local netId = VehToNet(closestVeh)
  NetworkRequestControlOfEntity(closestVeh)
  local t = GetGameTimer() + 2000
  while not NetworkHasControlOfEntity(closestVeh) and GetGameTimer() < t do Wait(10) end

  SetEntityAsMissionEntity(closestVeh, true, true)
  SetVehicleEngineOn(closestVeh, false, true, true)
  SetVehicleDoorsLocked(closestVeh, 2)
  SetVehicleHandbrake(closestVeh, true)

  SetEntityCoordsNoOffset(closestVeh, slotData.coords.x, slotData.coords.y, slotData.coords.z, false, false, false)
  SetEntityHeading(closestVeh, slotData.heading)

  TriggerServerEvent('scrapyard:sv:placeVehicle', yard.id, slotIndex, netId)

  Wait(150) 
  doLift(closestVeh, slotData.coords, slotData.heading)
end


RegisterNetEvent('scrapyard:sell:result', function(sold, total)
    for _, v in ipairs(sold) do
        Bridge.Notify((L('total')):format(v.count, v.item, v.price))
    end

    Bridge.Notify((L('total')):format(total), 'success')
end)

CreateThread(function()
    local cfg = Config.SellShop
    local ped = CreatePed(
        0,
        GetHashKey(cfg.ped.model),
        cfg.coords.x, cfg.coords.y, cfg.coords.z - 1.0,
        cfg.ped.heading,
        false,
        true
    )

    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)

    exports.ox_target:addLocalEntity(ped, {
        {
            label = L('sell_scrap'),
            icon = 'fa-solid fa-dollar-sign',
            distance = 2.0,
            onSelect = function()
                TriggerServerEvent('scrapyard:sell:request')
            end
        }
    })
end)



-- ===== Main world setup =====
CreateThread(function()
  math.randomseed(GetGameTimer())
  Bridge.Detect()
  Bridge.ClientInit()

  for _, y in ipairs(Config.Yards) do
    ensureBlipForYard(y)
    y._npcPed = spawnNPC(y.npc)

    local opts = {
      {
        label = y.label or L('npc_title'),
        icon = 'user-gear',
        onSelect = function() openNpcMenu(y) end
      }
    }
    Bridge.AddEntityTarget(y._npcPed, opts, 2.0)
  end
end)

CreateThread(function()
  while true do
    Wait(0)
    local ped = PlayerPedId()
    local p = GetEntityCoords(ped)

    if State.reserved then
      local yardId = State.reserved.yardId
      local slotIndex = State.reserved.slotIndex
      local slotData = State.reserved.slotData
      local d = dist(p, slotData.coords)

      if d < Config.Marker.drawDist then
        drawMarkerAt(slotData.coords)
      end

      if d < Config.SlotInteractRadius then
        helpText(L('press_place'))
        if IsControlJustPressed(0, 38) then
          local yard
          for _, y in ipairs(Config.Yards) do if y.id == yardId then yard = y break end end
          if yard then
            tryPlaceAtSlot(yard, slotIndex, slotData)
          end
        end
      end
    end

    if State.placed and State.placed.veh and DoesEntityExist(State.placed.veh) then
      local d = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(State.placed.veh))

          if d < 10.0 then
                if not State.targetsSpawned then
                
                end
          else
            if State.targetsSpawned then
                removeAllVehicleTargets()
            end
        end
    end
  end
end)
