local Widgets = require("src.ui.widgets")

local Title = {}

function Title.new(app)
  local self = { app=app, buttons={} }
  return setmetatable(self, {__index=Title})
end

function Title:enter()
  local w,h = love.graphics.getDimensions()
  local bw,bh = 260,48
  local x = w/2-bw/2
  self.buttons = {
    Widgets.Button.new{ x=x, y=h*0.45, w=bw,h=bh, label="Start", onClick=function() self.app.screenManager:goto("pregame") end },
    Widgets.Button.new{ x=x, y=h*0.45+64, w=bw,h=bh, label="Settings", onClick=function() self.app.screenManager:goto("settings") end },
    Widgets.Button.new{ x=x, y=h*0.45+128, w=bw,h=bh, label="Quit", onClick=function() love.event.quit() end },
  }
end

function Title:update(dt)
  local mx,my = love.mouse.getPosition()
  for _,b in ipairs(self.buttons) do b:update(mx,my) end
end

function Title:draw()
  local w,h = love.graphics.getDimensions()
  love.graphics.clear(0.08,0.08,0.1,1)
  for i=0,40 do
    local t=i/40
    love.graphics.setColor(0.1+t*0.05,0.08,0.15+t*0.1,0.3)
    love.graphics.circle("line", w/2.1, h/2, 60 + i*18)
  end
  self.app:setFont("large")
  love.graphics.setColor(1,1,1,1)
  love.graphics.printf("SMASH MARBLES", 0, h*0.22, w, "center")
  self.app:setFont("small")
  love.graphics.setColor(0.75,0.75,0.8,1)
  love.graphics.printf("Motion-driven marble combat", 0, h*0.22+62, w, "center")
  for _,b in ipairs(self.buttons) do b:draw() end
end

function Title:mousepressed(x,y,b) for _,btn in ipairs(self.buttons) do if btn:mousepressed(x,y,b) then return end end end

return Title
