local Marble = require("src.game.marble")
local Physics = require("src.game.physics")
local Explosion = require("src.game.explosion")
local util = require("lib.util")

local Match = {}
Match.__index = Match

function Match.new(players, cfg, W, H)
  local self = setmetatable({}, Match)
  self.cfg = cfg
  self.W, self.H = W, H
  self.players = players
  self.marbles = {}
  self.explosions = {}
  self.time = 0
  self.state = "ready" -- ready, running, finished
  self.readyTimer = 2.0
  self.winner = nil
  self.leaderboard = {}
  self.eliminationOrder = {} -- {marble, time}
  self:spawnMarbles()
  return self
end

function Match:spawnMarbles()
  local cx,cy = self.W/2, self.H/2
  -- spawn around screen center (no orbiter)
  local baseR = self.W * 0.3  -- spread out from center
  local band = math.min(self.W,self.H) * 0.3  -- wider band
  local count = #self.players
  for i,p in ipairs(self.players) do
    local angle = (i-1) / math.max(1,count) * math.pi * 2 + love.math.random()*0.4
    local dist = baseR + love.math.random() * band
    local x = cx + math.cos(angle) * dist
    local y = cy + math.sin(angle) * dist
    -- keep inside bounds
    x = util.clamp(x, 60, self.W-60)
    y = util.clamp(y, 60, self.H-60)
    -- tangential velocity in random direction (no orbiter reference)
    local speed = 35 + love.math.random()*20
    -- randomize direction
    local angle = angle + love.math.random() * 0.4
    local tx, ty = math.cos(angle), math.sin(angle)
    if love.math.random() < 0.5 then tx, ty = -tx, -ty end
    self.marbles[#self.marbles+1] = Marble.new{
      id=i,
      youtubeId=p.youtube_id,
      name=p.username or "Unknown",
      comment=p.comment_text or "",
      avatarImage=p.avatarImage,
      x=x, y=y,
      vx=tx*speed, vy=ty*speed,
      radius=self.cfg.marbleRadius or 22,
      hue=love.math.random(),
    }
  end
end

function Match:update(dt, motionField)
  -- cap dt
  dt = math.min(dt, 1/30)

  -- update explosions
  for i=#self.explosions,1,-1 do
    self.explosions[i]:update(dt)
    if not self.explosions[i].alive then table.remove(self.explosions, i) end
  end

  if self.state == "ready" then
    self.readyTimer = self.readyTimer - dt
    if self.readyTimer <= 0 then self.state = "running" end
    return
  end
  if self.state == "finished" then return end

  self.time = self.time + dt

  -- physics substeps for stability
  local steps = 2
  local sdt = dt/steps
  for _=1,steps do
    Physics.applyMotion(self.marbles, motionField, self.W, self.H, self.cfg, sdt)
    Physics.collideMarbles(self.marbles, self.cfg)
    Physics.integrate(self.marbles, self.cfg, sdt, self.W, self.H)
  end

  -- update survival times
  for _,m in ipairs(self.marbles) do
    if m.alive then m.survivalTime = self.time end
  end

  -- bounds/elimination
  local eliminated = Physics.checkBounds(self.marbles, self.W, self.H, self.cfg)
  for _,e in ipairs(eliminated) do
    e.marble.survivalTime = self.time
    self.eliminationOrder[#self.eliminationOrder+1] = { marble=e.marble, time=self.time }
    self.explosions[#self.explosions+1] = Explosion.new(e.x, e.y, e.edge, self.W, self.H)
    if self.onEliminate then self.onEliminate(e) end
  end

  self:checkWin()
end

function Match:aliveCount()
  local n=0
  for _,m in ipairs(self.marbles) do if m.alive then n=n+1 end end
  return n
end

function Match:checkWin()
  local alive = {}
  for _,m in ipairs(self.marbles) do if m.alive then alive[#alive+1]=m end end
  if #alive <= 1 and #self.marbles > 1 then
    self.state = "finished"
    self.winner = alive[1]
    self:buildLeaderboard()
  elseif #self.marbles <= 1 then
    self.state = "finished"
    self.winner = alive[1]
    self:buildLeaderboard()
  end
end

function Match:buildLeaderboard()
  local board = {}
  for _,m in ipairs(self.marbles) do
    board[#board+1] = {
      name = m.name,
      avatarImage = m.avatarImage,
      survivalTime = m.survivalTime,
      damage = m.damage,
      alive = m.alive,
      winner = (self.winner == m),
    }
  end
  table.sort(board, function(a,b)
    if a.winner ~= b.winner then return a.winner end
    return a.survivalTime > b.survivalTime
  end)
  self.leaderboard = board
end

function Match:draw(bgImage, motionField, showDebug)
  local W,H = self.W,self.H

  if bgImage then
    love.graphics.setColor(1,1,1,1)
    local iw,ih = bgImage:getDimensions()
    local sx,sy = W/iw, H/ih
    love.graphics.draw(bgImage, 0,0, 0, sx,sy)
    -- subtle darken for HUD readability, but keep video visible
    love.graphics.setColor(0,0,0,0.10)
    love.graphics.rectangle("fill", 0,0,W,H)
  else
    love.graphics.clear(0.05,0.05,0.08,1)
    love.graphics.setColor(0.6,0.6,0.7,0.8)
    love.graphics.printf("No video stream - configure Playlist URL (m3u8) in Settings", 0, H-30, W, "center")
  end

  if showDebug and motionField then
    motionField:drawDebug(W,H)
  end

  for _,m in ipairs(self.marbles) do m:draw(showDebug) end
  for _,e in ipairs(self.explosions) do e:draw() end

  -- HUD
  love.graphics.setColor(0,0,0,0.45)
  love.graphics.rectangle("fill", 10,10, 300, 92, 6,6)
  love.graphics.setColor(1,1,1,1)
  love.graphics.print("Time: " .. util.formatTime(self.time), 20, 18)
  love.graphics.print("Alive: " .. self:aliveCount() .. " / " .. #self.marbles, 20, 38)
  love.graphics.print("Damage x" .. string.format("%.2f", self.cfg.damageMultiplier or 1), 20, 58)
  love.graphics.print("State: " .. self.state, 20, 78)

  if self.state == "ready" then
    love.graphics.setColor(0,0,0,0.5)
    love.graphics.rectangle("fill", 0,H/2-60, W,120)
    love.graphics.setColor(1,1,1,1)
    local text = self.readyTimer > 1 and "READY?" or "GO!"
    local old = love.graphics.getFont()
    if not self._readyFont then self._readyFont = love.graphics.newFont(64) end
    love.graphics.setFont(self._readyFont)
    love.graphics.printf(text, 0, H/2-36, W, "center")
    love.graphics.setFont(old)
  end
end

return Match
