local ScreenManager = {}
ScreenManager.__index = ScreenManager

function ScreenManager.new()
  return setmetatable({ current=nil, screens={} }, ScreenManager)
end

function ScreenManager:register(name, screen)
  self.screens[name] = screen
  screen.manager = self
  screen.name = name
end

function ScreenManager:goto(name, params)
  if self.current and self.current.leave then self.current:leave() end
  local s = self.screens[name]
  assert(s, "Unknown screen: " .. tostring(name))
  self.current = s
  if s.enter then s:enter(params or {}) end
end

function ScreenManager:update(dt)
  if self.current and self.current.update then self.current:update(dt) end
end
function ScreenManager:draw()
  if self.current and self.current.draw then self.current:draw() end
end
function ScreenManager:mousepressed(x,y,b)
  if self.current and self.current.mousepressed then self.current:mousepressed(x,y,b) end
end
function ScreenManager:mousereleased(x,y,b)
  if self.current and self.current.mousereleased then self.current:mousereleased(x,y,b) end
end
function ScreenManager:mousemoved(x,y,dx,dy)
  if self.current and self.current.mousemoved then self.current:mousemoved(x,y,dx,dy) end
end
function ScreenManager:wheelmoved(dx,dy)
  if self.current and self.current.wheelmoved then self.current:wheelmoved(dx,dy) end
end
function ScreenManager:keypressed(key,scancode,isrepeat)
  if self.current and self.current.keypressed then self.current:keypressed(key,scancode,isrepeat) end
end
function ScreenManager:textinput(t)
  if self.current and self.current.textinput then self.current:textinput(t) end
end

return ScreenManager