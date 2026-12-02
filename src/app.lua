local Config = require("src.config")
local ScreenManager = require("src.ui.screen_manager")
local PlayerCache = require("src.player_cache")

local App = {}
App.__index = App

function App.new()
  local self = setmetatable({}, App)
  self.config = Config.load()
  self.players = {}
  self.lastMatch = nil
  self.screenManager = ScreenManager.new()
  self.fonts = {}
  self.sounds = {}
  return self
end

function App:load()
  self.fonts.large = love.graphics.newFont(48)
  self.fonts.medium = love.graphics.newFont(28)
  self.fonts.small = love.graphics.newFont(16)
  self.fonts.tiny = love.graphics.newFont(13)
  love.graphics.setFont(self.fonts.small)

  if love.filesystem.getInfo("assets/sounds/explosion.wav") then
    self.sounds.explosion = love.audio.newSource("assets/sounds/explosion.wav", "static")
  elseif love.filesystem.getInfo("assets/sounds/explosion.ogg") then
    self.sounds.explosion = love.audio.newSource("assets/sounds/explosion.ogg", "static")
  elseif love.filesystem.getInfo("death.mp3") then
    self.sounds.explosion = love.audio.newSource("death.mp3", "static")
  end
  -- marble death sound: prefer death.mp3
  if love.filesystem.getInfo("death.mp3") then
    self.sounds.death = love.audio.newSource("death.mp3", "static")
  elseif love.filesystem.getInfo("assets/sounds/explosion.wav") then
    self.sounds.death = love.audio.newSource("assets/sounds/explosion.wav", "static")
  end
  if not self.sounds.death then
    -- fallback generated boom
    local sr = 44100
    local len = math.floor(sr*0.5)
    local sd = love.sound.newSoundData(len, sr, 16, 1)
    for i=0,len-1 do
      local t = i/sr
      local env = math.exp(-t*8)
      local noise = (love.math.random()*2-1)
      local boom = math.sin(2*math.pi*(80-60*t)*t)
      sd:setSample(i, (noise*0.6 + boom*0.4) * env * 0.6)
    end
    self.sounds.death = love.audio.newSource(sd)
  end
  if love.filesystem.getInfo("assets/sounds/ui_click.ogg") then
    self.sounds.click = love.audio.newSource("assets/sounds/ui_click.ogg", "static")
  end
  if not self.sounds.explosion then
    local sr = 44100
    local len = math.floor(sr*0.5)
    local sd = love.sound.newSoundData(len, sr, 16, 1)
    for i=0,len-1 do
      local t = i/sr
      local env = math.exp(-t*8)
      local noise = (love.math.random()*2-1)
      local boom = math.sin(2*math.pi*(80-60*t)*t)
      sd:setSample(i, (noise*0.6 + boom*0.4) * env * 0.6)
    end
    self.sounds.explosion = love.audio.newSource(sd)
  end

  self:loadCachedPlayers()
end

function App:loadCachedPlayers()
  local cached = PlayerCache.load()
  if not cached then return end
  self.players = cached
  for _,p in ipairs(self.players) do
    local imgPath = p.avatar_cache
    if imgPath and love.filesystem.getInfo(imgPath) then
      local ok,img = pcall(love.graphics.newImage, imgPath)
      if ok then p.avatarImage = img end
    end
  end
end

function App:savePlayers()
  return PlayerCache.save(self.players)
end

function App:saveConfig()
  return Config.save(self.config)
end

function App:playSound(name)
  local s = self.sounds[name]
  if not s then return end
  local clone = s:clone()
  clone:setVolume(self.config and self.config.volume or 1.0)
  clone:play()
end

function App:setFont(name)
  love.graphics.setFont(self.fonts[name] or self.fonts.small)
end

return App
