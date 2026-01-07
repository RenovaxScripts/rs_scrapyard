Config = {}

-- ============ Core switches ============
Config.Framework = 'auto'            -- 'auto' | 'esx' | 'qb'
Config.Target = 'auto'               -- 'auto' | 'ox_target' | 'qb-target'
Config.NotifyProgress = 'auto'       -- 'auto' (ox_lib if present, otherwise framework fallback)
Config.Inventory = 'auto'            -- 'auto' | 'ox_inventory' | 'qb-inventory' | 'esx'

Config.Locale = 'en'

-- ============ General ============
Config.Debug = false
Config.UseSounds = true
Config.SoundName = 'PICK_UP'         
Config.SoundSet  = 'HUD_FRONTEND_DEFAULT_SOUNDSET'

Config.ReservationCooldownSeconds = 180 
Config.SlotTimeoutSeconds = 120            
Config.DeleteVehicleDelaySeconds = 10      
Config.OnlyOwnerVehicles = false          -- allow dismantling only for vehicle owners

Config.Marker = {
  enabled = true,
  type = 2,
  scale = vec3(0.35, 0.35, 0.35),
  drawDist = 30.0,
}

Config.SlotInteractRadius = 2.5

-- ============ Restrictions / anti-exploit ============
Config.Restrictions = {
  -- vehicles that cannot be dismantled (models)
  ModelBlacklist = {
    -- 'police', 'police2', 'ambulance'
  },

  ModelWhitelist = { -- if filled, only these are allowed
    -- 'adder'
  },

  -- vehicle class blacklist (0..21) e.g., 18 = emergency
  ClassBlacklist = { 18 },

  -- job blacklist (if you don't want cops/EMS to use scrapyard)
  JobBlacklist = {
    'police',
    'ambulance',
    'sheriff',
    'government',
    'FBI',
    'sahp',
  },

  RequirePlayerAsDriver = false,
  NoOccupants = true,          
}

-- ============ Tools (items) ============
Config.Tools = {
  toolbox = { label = 'Toolbox', item = 'toolbox' },
  wrench = { label = 'Wrench', item = 'wrench' },
  advancedkit = { label = 'Advanced Kit', item = 'advancedkit' },
}

-- ============ Timings (ms) ============
Config.Timings = {
  Hood = { min = 6000, max = 11000, anim = { dict='mini@repair', clip='fixing_a_ped' }, tool = 'wrench' },
  Trunk = { min = 6000, max = 11000, anim = { dict='mini@repair', clip='fixing_a_ped' }, tool = 'wrench' },
  Door = { min = 5500, max = 9500,  anim = { dict='mini@repair', clip='fixing_a_ped' }, tool = 'wrench' },
  Wheel = { min = 5000, max = 9000,  anim = { dict='mini@repair', clip='fixing_a_ped' }, tool = 'toolbox' },

  EngineItem = { min = 6500, max = 12000, anim = { dict='mini@repair', clip='fixing_a_ped' } },

  ScrapFinal = { min = 7000, max = 14000, anim = { dict='amb@world_human_welding@male@base', clip='base' }, tool = 'toolbox' }
}

-- ============ Rewards ============
-- Each part has a list of possible drops: { item, min, max, chance (0..1) }
Config.Rewards = {
  Hood = {
    { item = 'scrap_metal', min = 2, max = 5, chance = 1.00 },
    { item = 'plastic',    min = 1, max = 3, chance = 0.60 },
  },
  Trunk = {
    { item = 'scrap_metal', min = 2, max = 5, chance = 1.00 },
    { item = 'plastic',    min = 1, max = 2, chance = 0.45 },
  },
  Door = {
    { item = 'scrap_metal', min = 1, max = 3, chance = 1.00 },
    { item = 'plastic',    min = 0, max = 2, chance = 0.55 },
  },
  Wheel = {
    { item = 'rubber',     min = 1, max = 2, chance = 1.00 },
    { item = 'scrap_metal',min = 0, max = 2, chance = 0.40 },
  },
  Engine = {
    Catalytic = {
      { item = 'catalyst', min = 1, max = 1, chance = 0.35 },
      { item = 'scrap_metal', min = 1, max = 3, chance = 1.0 },
    },
    SparkPlugs = {
      { item = 'sparkplugs', min = 1, max = 4, chance = 0.80 },
    },
    Battery = {
      { item = 'car_battery', min = 1, max = 1, chance = 0.70 },
    },
    ABS = {
      { item = 'abs_unit', min = 1, max = 1, chance = 0.25 },
      { item = 'scrap_metal', min = 1, max = 2, chance = 1.0 },
    },
    Alternator = {
      { item = 'alternator', min = 1, max = 1, chance = 0.35 },
    },
    Radiator = {
      { item = 'radiator', min = 1, max = 1, chance = 0.40 },
    },
    ECU = {
      { item = 'ecu', min = 1, max = 1, chance = 0.30 },
    },
    Turbo = {
      { item = 'turbo', min = 1, max = 1, chance = 0.18 },
    }
  },
  Final = {
    { item = 'scrap_metal', min = 4, max = 10, chance = 1.00 },
    { item = 'plastic',    min = 1, max = 5,  chance = 0.75 },
    { item = 'vehicle_scrap_token', min = 1, max = 1, chance = 0.20 },
  }
}

-- Turbo
Config.Turbo = {
  -- allow turbo only for certain classes (e.g., 6 sports, 7 super) or chance.
  AllowedClasses = { 6, 7, 5 },
  ExtraChanceMultiplier = 1.0, -- can be decreased/increased
}

-- ============ Estimate (NPC option) ============
Config.EstimateByClass = {
  defaultMin = 150,
  defaultMax = 450,
  perClass = {
    [0] = { 120, 300 }, -- compacts
    [1] = { 140, 320 },
    [2] = { 160, 350 },
    [3] = { 170, 380 },
    [4] = { 180, 420 },
    [5] = { 200, 520 },
    [6] = { 220, 600 }, -- sports
    [7] = { 260, 750 }, -- super
    [8] = { 130, 300 }, -- motorcycles
    [18]= { 0, 0 },     -- emergency (typically blocked)
  }
}

-- ============ Discord logging ============
Config.Discord = {
  enabled = false,
  webhook = '',
  botName = 'Scrapyard',
  color = 16753920
}

-- ============ Multi scrapyards ============
Config.Yards = {
  {
    id = 'yard1',
    label = 'Scrapyard La Puerta',
    zone = { center = vec3(-457.1, -1715.9, 18.7), radius = 65.0 },

    npc = {
      coords = vec4(-467.92, -1710.53, 18.69, 160.0),
      model = 's_m_y_xmech_02',
      scenario = 'WORLD_HUMAN_CLIPBOARD'
    },

    blip = {
      enabled = true,
      sprite = 318,
      color = 47,
      scale = 0.85,
      name = 'Scrapyard'
    },

    slots = {
      { coords = vec3(-468.0526, -1678.4335, 19.0409), heading = 350.8492 },
      { coords = vec3(-450.8575, -1691.5878, 18.9533), heading = 343.0510 },
      { coords = vec3(-426.9006, -1691.0594, 19.0291), heading = 336.6408 },
      { coords = vec3(-465.9986, -1718.7068, 18.6842), heading = 109.0209 },
    }
  },
}

Config.SellShop = {
    coords = vec3(-498.7754, -1714.0453, 19.9666),
    ped = {
        model = 's_m_m_dockwork_01',
        heading = 97.0
    },

    items = {
        scrap_metal = { price = 5 },
        catalyst   = { price = 12 },
        car_battery = { price = 10 },
        sparkplugs  = { price = 30 },
        plastic    = { price = 3 },
        rubber     = { price = 4 },
        abs_unit   ={ price = 4 },
        alternator ={ price = 8 },
        radiator   ={ price = 7 },
        ecu        ={ price = 15 },
        turbo      ={ price = 50 },
    }
}


Config.EngineItems = {
  { key='Catalytic',  label='Catalytic Converter', tool='wrench',  timeKey='EngineItem' },
  { key='SparkPlugs', label='Spark Plugs',      tool='toolbox', timeKey='EngineItem' },
  { key='Battery',    label='Battery',          tool='toolbox', timeKey='EngineItem' },
  { key='ABS',        label='ABS Unit',         tool='wrench',  timeKey='EngineItem' },

  { key='Alternator', label='Alternator',      tool='wrench',  timeKey='EngineItem' },
  { key='Radiator',   label='Radiator',        tool='toolbox', timeKey='EngineItem' },
  { key='ECU',        label='ECU Unit',        tool='advancedkit', timeKey='EngineItem' },
  { key='Turbo',      label='Turbo',           tool='advancedkit', timeKey='EngineItem', turbo=true },
}
