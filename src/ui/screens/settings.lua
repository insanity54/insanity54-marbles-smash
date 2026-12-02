local Widgets = require("src.ui.widgets")
local util = require("lib.util")

local Settings = {}

function Settings.new(app)
  return setmetatable({ app=app, widgets={}, status="", statusColor={1,1,1,1}, fetching=false, fetchThread=nil, fetchErrors={} }, {__index=Settings})
end

function Settings:enter()
  local cfg = self.app.config
  local w,h = love.graphics.getDimensions()
  -- left column: controls
    local leftX = 80
  -- right column: sliders and buttons
  local rightX = 620

  self.status = ""

  -- left column: playlist and url inputs
  self.playlistInput = Widgets.TextInput.new{ x=leftX, y=110, w=480, h=34, label="Playlist URL (m3u8)", text=cfg.playlistUrl or cfg.rtmpUrl or "", placeholder="https://example.com/stream.m3u8" }
  self.urlsInput = Widgets.TextArea.new{ x=leftX, y=180, w=480, h=150, label="YouTube Video/Channel URLs (one per line) - fetched via yt-dlp", text=cfg.youtubeUrls or "", placeholder="https://www.youtube.com/watch?v=..." }

  -- left column: buttons
  self.fetchBtn = Widgets.Button.new{ x=leftX, y=360, w=200, h=40, label="Fetch Players", onClick=function() self:fetchPlayers() end }
  self.clearCacheBtn = Widgets.Button.new{ x=leftX, y=410, w=200, h=34, label="Clear Player Cache", onClick=function()
    self.app.players = {}
    love.filesystem.remove("cache/players.json")
    self.status = "Player cache cleared."
    self.statusColor = {0.8,0.8,0.8,1}
    self.fetchErrors = {}
  end }

  -- status text on left
  self.statusTextY = 460

  -- right column: sliders with vertical spread
  self.damageSlider = Widgets.Slider.new{ x=rightX, y=80, w=520, label="Damage Multiplier", min=0, max=5.0, value=cfg.damageMultiplier or 1.0, format=function(v) return string.format("%.2f", v) end }
  self.volumeSlider = Widgets.Slider.new{ x=rightX, y=140, w=520, label="Volume", min=0, max=1, value=cfg.volume or 1.0, format=function(v) return string.format("%.0f%%", v*100) end }
  self.motionSlider = Widgets.Slider.new{ x=rightX, y=200, w=520, label="Motion Force Scale", min=0, max=300, value=cfg.motionForceScale or 120, format=function(v) return string.format("%.0f", v) end }
  self.thresholdSlider = Widgets.Slider.new{ x=rightX, y=260, w=520, label="Motion Damage Threshold", min=0, max=200, value=cfg.motionDamageThreshold or 35, format=function(v) return string.format("%.0f", v) end }
  self.attackForceSlider = Widgets.Slider.new{ x=rightX, y=320, w=520, label="Attack Force Scale", min=0, max=30, value=cfg.attackForceScale or 3.0, format=function(v) return string.format("%.1f", v) end }
  self.attackHitboxRaritySlider = Widgets.Slider.new{ x=rightX, y=380, w=520, label="Attack Hitbox Rarity", min=0.05, max=1.0, value=cfg.attackHitboxRarity or 0.5, format=function(v) return string.format("%.2f", v) end }
  self.attackHitboxSizeSlider = Widgets.Slider.new{ x=rightX, y=440, w=520, label="Attack Hitbox Size", min=0.0, max=1.0, value=cfg.attackHitboxSize or 0.2, format=function(v) return string.format("%.2f", v) end }
  self.gravityWellSlider = Widgets.Slider.new{ x=rightX, y=500, w=520, label="Gravity Well Force", min=0, max=1000, value=cfg.gravityWellForce or 30.0, format=function(v) return string.format("%.0f", v) end }
  self.attackMinAreaSlider = Widgets.Slider.new{ x=rightX, y=560, w=520, label="Attack Min Area", min=0, max=2000, value=cfg.attackMinArea or 500, format=function(v) return string.format("%.0f", v) end }
  self.attackThresholdSlider = Widgets.Slider.new{ x=rightX, y=620, w=520, label="Attack Motion Threshold", min=0, max=100, value=cfg.attackThreshold or 25, format=function(v) return string.format("%.1f", v) end }

  -- right column: back button
  self.backBtn = Widgets.Button.new{ x=rightX, y=660, w=120, h=44, label="Back", onClick=function() self.app.screenManager:goto("title") end }

  -- right column: widgets list
  self.leftX = 80
  self.rightX = 620
  self.widgets = { self.playlistInput, self.urlsInput, self.fetchBtn, self.clearCacheBtn, self.damageSlider, self.volumeSlider, self.motionSlider, self.thresholdSlider, self.attackForceSlider, self.attackHitboxRaritySlider, self.attackHitboxSizeSlider, self.gravityWellSlider, self.attackMinAreaSlider, self.attackThresholdSlider, self.backBtn }
end

local function cleanUrl(s)
  -- remove all whitespace including internal spaces/newlines pasted accidentally
  return tostring(s or ""):gsub("%s+", "")
end

function Settings:save()
  local cfg = self.app.config
  cfg.playlistUrl = cleanUrl(self.playlistInput.text)
  cfg.rtmpUrl = cfg.playlistUrl -- backward compat
  -- clean each URL line but preserve line breaks
  local lines = {}
  for _,line in ipairs(util.splitLines(self.urlsInput.text)) do
    local c = cleanUrl(line)
    if c ~= "" then lines[#lines+1] = c end
  end
  cfg.youtubeUrls = table.concat(lines, "\n")
  self.urlsInput.text = cfg.youtubeUrls
  self.playlistInput.text = cfg.playlistUrl
  cfg.damageMultiplier = self.damageSlider.value
  cfg.volume = self.volumeSlider.value
  cfg.motionForceScale = self.motionSlider.value
  cfg.attackForceScale = self.attackForceSlider.value
  cfg.attackHitboxRarity = self.attackHitboxRaritySlider.value
  cfg.attackHitboxSize = self.attackHitboxSizeSlider.value
  cfg.gravityWellForce = self.gravityWellSlider.value
  cfg.attackMinArea = self.attackMinAreaSlider.value
  cfg.attackThreshold = self.attackThresholdSlider.value
  cfg.motionDamageThreshold = self.thresholdSlider.value
  self.app:saveConfig()
  self.status = "Settings saved."
  self.statusColor = {0.6,1,0.6,1}
end

function Settings:fetchPlayers()
  self:save()
  local urls = util.splitLines(self.app.config.youtubeUrls)
  if #urls == 0 then
    self.status = "Enter at least one YouTube URL."
    self.statusColor = {1,0.5,0.5,1}
    return
  end
  self.fetching = true
  self.fetchBtn.enabled = false
  self.fetchErrors = {}
  self.status = "Fetching players via yt-dlp... (background thread)"
  self.statusColor = {1,1,0.7,1}

  self.fetchThread = love.thread.newThread("src/youtube_fetch_thread.lua")
  self.fetchThread:start({
    urls = urls,
    identity = love.filesystem.getIdentity(),
  })
end

function Settings:update(dt)
  local mx,my = love.mouse.getPosition()
  for _,w in ipairs(self.widgets) do if w.update then w:update(mx,my) end end
  if self.fetching and self.fetchThread then
    local err = self.fetchThread:getError()
    if err then
      self.fetching = false
      self.fetchBtn.enabled = true
      self.status = "Fetch error: " .. tostring(err)
      self.statusColor = {1,0.4,0.4,1}
    end
    local ch = love.thread.getChannel("yt_fetch_result")
    local msg = ch:pop()
    if msg then
      local json = require("lib.json")
      local ok, data = pcall(json.decode, msg)
      self.fetching = false
      self.fetchBtn.enabled = true
      if ok and data then
        local newPlayers = data.players or {}
        self.fetchErrors = {}
        for _,e in ipairs(data.errors or {}) do
          local clean = tostring(e):gsub("<[^>]*>", ""):gsub("%s+", " ")
          self.fetchErrors[#self.fetchErrors+1] = clean
        end

        if #newPlayers > 0 then
          self.app.players = newPlayers
          for _,p in ipairs(self.app.players) do
            if p.avatar_cache and love.filesystem.getInfo(p.avatar_cache) then
              local ok2, img = pcall(love.graphics.newImage, p.avatar_cache)
              if ok2 then p.avatarImage = img end
            end
          end
          self.app:savePlayers()
        end

        local n = #self.app.players
        if #self.fetchErrors > 0 then
          local first = self.fetchErrors[1]
          if #newPlayers == 0 and n > 0 then
            self.status = "Fetch failed; kept " .. n .. " cached players. " .. tostring(first)
          else
            self.status = "Fetched " .. #newPlayers .. " players. Warning: " .. tostring(first)
          end
          if #self.fetchErrors > 1 then
            self.status = self.status .. " (+" .. (#self.fetchErrors-1) .. " more)"
          end
          for _,e in ipairs(self.fetchErrors) do print("[youtube]", e) end
        else
          self.status = "Fetched " .. n .. " players."
        end
        self.statusColor = (#newPlayers > 0) and {0.6,1,0.6,1} or ((n > 0) and {1,0.8,0.5,1} or {1,0.7,0.5,1})
      else
        self.status = "Failed to parse fetch result."
        self.statusColor = {1,0.4,0.4,1}
      end
    end
  end
  -- auto-save whenever inputs change
  self:save()
end

function Settings:draw()
  local w,h = love.graphics.getDimensions()
  love.graphics.clear(0.07,0.07,0.09,1)
  self.app:setFont("medium")
  love.graphics.setColor(1,1,1,1)
  love.graphics.print("Settings", 80, 40)
  self.app:setFont("small")
  for _,wid in ipairs(self.widgets) do wid:draw() end

  -- left column info labels
  love.graphics.setColor(0.7,0.7,0.8,1)
  love.graphics.print("Loaded players: " .. tostring(#self.app.players), self.leftX + 20, self.statusTextY - 20)
  love.graphics.setColor(0.55,0.55,0.6,1)
  love.graphics.print("Uses yt-dlp (no YouTube API key).", self.leftX + 20, self.statusTextY + 25)

  love.graphics.setColor(self.statusColor)
  love.graphics.printf(self.status, self.leftX, 640, w-160, "left")

  if self.fetching then
    love.graphics.setColor(1,1,0.6,1)
    love.graphics.print("Fetching...", self.leftX, 510)
  end
end

function Settings:mousepressed(x,y,b)
  local focusedWidget = nil
  for _,w in ipairs(self.widgets) do
    if w.mousepressed then
      local r = w:mousepressed(x,y,b)
      if r and (w.setFocused or w.focused ~= nil) then focusedWidget = w end
    end
  end
  if b == 1 then
    for _,w in ipairs(self.widgets) do
      if w.setFocused and w ~= focusedWidget then w:setFocused(false) end
    end
  end
  return focusedWidget ~= nil
end
function Settings:mousereleased(x,y,b) for _,w in ipairs(self.widgets) do if w.mousereleased then w:mousereleased(x,y,b) end end end
function Settings:mousemoved(x,y,dx,dy) for _,w in ipairs(self.widgets) do if w.mousemoved then w:mousemoved(x,y,dx,dy) end end end
function Settings:textinput(t) for _,w in ipairs(self.widgets) do if w.textinput then w:textinput(t) end end end
function Settings:keypressed(key,sc,isrepeat) for _,w in ipairs(self.widgets) do if w.keypressed then w:keypressed(key,sc,isrepeat) end end end
function Settings:wheelmoved(dx,dy) for _,w in ipairs(self.widgets) do if w.wheelmoved then w:wheelmoved(dx,dy) end end end

return Settings
