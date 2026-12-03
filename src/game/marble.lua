local util = require("lib.util")

local Marble = {}
Marble.__index = Marble

function Marble.new(opts)
  local self = setmetatable({}, Marble)
  self.id = opts.id
  self.youtubeId = opts.youtubeId
  self.name = opts.name or "Unknown"
  self.avatarImage = opts.avatarImage -- love Image
  self.x = opts.x or 0
  self.y = opts.y or 0
  self.vx = opts.vx or 0
  self.vy = opts.vy or 0
  self.radius = opts.radius or 22
  self.mass = self.radius * self.radius
  self.damage = 0
  self.alive = true
  self.eliminatedAt = nil
  self.survivalTime = 0
  self.hue = opts.hue or love.math.random()
  self.lastMotionForce = 0
  self.motionAccelX = 0
  self.motionAccelY = 0
  self.attackAccelX = 0
  self.attackAccelY = 0
  return self
end

function Marble:vulnerability(cfg)
  return 1 + self.damage * (cfg.damageVulnerability or 0.015)
end

function Marble:update(dt, cfg)
  if not self.alive then return end
  self.survivalTime = self.survivalTime + dt
end

function Marble:applyForce(fx, fy, dt)
  self.vx = self.vx + (fx / self.mass) * dt
  self.vy = self.vy + (fy / self.mass) * dt
  self.lastMotionForce = math.sqrt(fx*fx + fy*fy)
  self.motionAccelX = fx
  self.motionAccelY = fy
end

function Marble:draw(showDebug)
  if not self.alive then return end
  local x,y,r = self.x,self.y,self.radius

  -- shadow
  love.graphics.setColor(0,0,0,0.25)
  love.graphics.circle("fill", x+3, y+4, r)

  -- draw single velocity direction arrow (debug)
  if showDebug then
    local speed = math.sqrt(self.vx*self.vx + self.vy*self.vy)
    if speed > 0.5 then
      local len = math.min(40, speed * 2)
      local nx, ny = self.vx / speed, self.vy / speed
      love.graphics.setColor(0, 1, 1, 0.8)
      love.graphics.line(x, y, x + nx * len, y + ny * len)
    end
  end

  love.graphics.stencil(function() love.graphics.circle("fill", x,y,r) end, "replace", 1)
  love.graphics.setStencilTest("greater", 0)

  if self.avatarImage then
    local img = self.avatarImage
    local iw,ih = img:getDimensions()
    local scale = (r*2) / math.min(iw,ih)
    love.graphics.setColor(1,1,1,1)
    love.graphics.draw(img, x, y, 0, scale, scale, iw/2, ih/2)
  else
    -- fallback when no avatar: subtle neutral fill
    love.graphics.setColor(0.2,0.2,0.2,0.35)
    love.graphics.circle("fill", x,y,r)
    love.graphics.setColor(1,1,1,0.9)
    love.graphics.printf(self.name:sub(1,2), x-r, y-7, r*2, "center")
  end

  -- radial gradient multiply approximation: darken edges, lighten top-left
  -- outer darkening
  for i=r,0,-1 do
    local t = i/r  -- 1 at edge, 0 center
    local edgeDark = (1-t)^1.5 * 0.65
    love.graphics.setColor(0,0,0,edgeDark*0.12)
    love.graphics.circle("fill", x, y, i)
  end
  -- highlight
  love.graphics.setColor(1,1,1,0.18)
  love.graphics.circle("fill", x-r*0.28, y-r*0.28, r*0.45)
  love.graphics.setColor(1,1,1,0.08)
  love.graphics.circle("fill", x-r*0.22, y-r*0.22, r*0.65)

  love.graphics.setStencilTest()

  -- damage tint
  if self.damage > 0 then
    if self.damage >= 250 then
      love.graphics.setColor(1, 0, 0, 1)
    else
      local t = util.clamp(self.damage / 150, 0, 0.55)
      love.graphics.setColor(1,0.2,0.1,t)
    end
    love.graphics.circle("fill", x,y,r)
  end

  -- no rim/border; avatar provides appearance

  -- name
  love.graphics.setColor(1,1,1,0.9)
  local font = love.graphics.getFont()
  local name = self.name
  if #name > 12 then name = name:sub(1,11).."." end
  local tw = font:getWidth(name)
  love.graphics.print(name, x - tw/2, y - r - 18)
end

function Marble:hueColor()
  local h = self.hue % 1
  local i = math.floor(h*6)
  local f = h*6 - i
  local q = 1-f
  i = i % 6
  if i==0 then return 1,f,0 end
  if i==1 then return q,1,0 end
  if i==2 then return 0,1,f end
  if i==3 then return 0,q,1 end
  if i==4 then return f,0,1 end
  return 1,0,q
end

return Marble
