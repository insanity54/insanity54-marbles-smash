local Explosion = {}
Explosion.__index = Explosion

function Explosion.new(x,y,edge,W,H)
  -- edge: "left","right","top","bottom"
  local self = setmetatable({}, Explosion)
  self.edge=edge
  self.age=0
  self.duration=0.7
  self.alive=true
  -- stretch inward based on edge
  if edge=="left" or edge=="right" then
    self.sx, self.sy = 2.8, 1.0
  else
    self.sx, self.sy = 1.0, 2.8
  end
  -- set center on screen edge (center, not edge of circle, on edge)
  local cx, cy = x, y
  if W then
    if edge=="left" then cx = 0
    elseif edge=="right" then cx = W
    elseif edge=="top" then cy = 0
    elseif edge=="bottom" then cy = H end
  end
  self.x, self.y = cx, cy
  self.ox, self.oy = 0, 0
  return self
end

function Explosion:update(dt)
  self.age = self.age + dt
  if self.age >= self.duration then self.alive=false end
end

function Explosion:draw()
  local t = self.age / self.duration
  local alpha = (1-t) * 0.9
  local scale = 0.6 + t*1.2
  local cx,cy = self.x + self.ox*(0.3+t*0.7), self.y + self.oy*(0.3+t*0.7)
  local rx,ry = 50*self.sx*scale, 50*self.sy*scale
  -- blurred white circle approximation: layered ellipses
  love.graphics.push()
  love.graphics.translate(cx,cy)
  love.graphics.scale(1, ry/rx)
  for i=10,1,-1 do
    local p=i/10
    local a = alpha * (1-p) * 0.25
    love.graphics.setColor(1,1,1,a)
    love.graphics.circle("fill", 0,0, rx*p)
  end
  love.graphics.setColor(1,1,1,alpha*0.8)
  love.graphics.circle("fill", 0,0, rx*0.25)
  love.graphics.pop()
end

return Explosion
