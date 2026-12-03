local json = require("lib.json")

local Config = {}

local DEFAULTS = {
  youtubeApiKey = "",
  youtubeUrls = "",
  playlistUrl = "",
  rtmpUrl = "",
  damageMultiplier = 1.0,
  volume = 1.0,
  motionForceScale = 50.0,
  attackForceScale = 3.0,
  attackHitboxRarity = 0.5,
  attackHitboxSize = 0.2,
  attackMinArea = 500.0,
  attackThreshold = 25.0,
  motionDamageThreshold = 45.0,
  killDamageThreshold = 250.0,
  orbiterDamagePerSecond = 12.0,
  damageVulnerability = 0.015,
  orbiterGravity = 50.0,
  marbleSelfAccel = 12.0,
gravityWellForce = 30.0,
  marbleTargetSpeed = 55.0,
  orbiterRadius = 28,
  marbleRadius = 22,
  maxPlayers = 100,
  displayScale = 1.0,
  motionDebug = true,
}

local PATH = "settings.json"

function Config.defaults()
  local t = {}
  for k,v in pairs(DEFAULTS) do t[k] = v end
  return t
end

function Config.load()
  local cfg = Config.defaults()
  if love.filesystem.getInfo(PATH) then
    local contents = love.filesystem.read(PATH)
    if contents and contents ~= "" then
      local ok, data = pcall(json.decode, contents)
      if ok and type(data) == "table" then
        for k,v in pairs(data) do
          if cfg[k] ~= nil then cfg[k] = v end
        end
      end
    end
  end
  return cfg
end

function Config.save(cfg)
  local out = {}
  for k,_ in pairs(DEFAULTS) do out[k] = cfg[k] end
  local ok, encoded = pcall(json.encode, out)
  if not ok then return false, encoded end
  return love.filesystem.write(PATH, encoded)
end

return Config
