local Widgets = require("src.ui.widgets")
local util = require("lib.util")

local Endgame = {}

function Endgame.new(app)
  return setmetatable({ app=app, buttons={}, data=nil, scroll=0 }, {__index=Endgame})
end

function Endgame:enter(params)
  self.data = params or self.app.lastMatch or {}
  self.scroll = 0
  local w,h = love.graphics.getDimensions()
  self.buttons = {
    Widgets.Button.new{ x=w/2-310, y=h-70, w=180,h=44, label="Rematch", onClick=function() self.app.screenManager:goto("game", { players=self.app.players }) end },
    Widgets.Button.new{ x=w/2-110, y=h-70, w=180,h=44, label="Pre-game", onClick=function() self.app.screenManager:goto("pregame") end },
    Widgets.Button.new{ x=w/2+90, y=h-70, w=180,h=44, label="Title", onClick=function() self.app.screenManager:goto("title") end },
  }
end

function Endgame:update(dt)
  local mx,my = love.mouse.getPosition()
  for _,b in ipairs(self.buttons) do b:update(mx,my) end
end

local function drawAvatar(x,y,r,entry)
  love.graphics.stencil(function() love.graphics.circle("fill", x,y,r) end, "replace", 1)
  love.graphics.setStencilTest("greater", 0)
  if entry.avatarImage then
    local img = entry.avatarImage
    local iw,ih = img:getDimensions()
    local scale = (r*2)/math.min(iw,ih)
    love.graphics.setColor(1,1,1,1)
    love.graphics.draw(img, x,y,0,scale,scale,iw/2,ih/2)
  else
    love.graphics.setColor(0.3,0.3,0.35,1)
    love.graphics.circle("fill", x,y,r)
  end
  -- shading
  for i=r,0,-1 do
    local t=i/r
    love.graphics.setColor(0,0,0,(1-t)^1.5*0.08)
    love.graphics.circle("fill", x,y,i)
  end
  love.graphics.setStencilTest()
  love.graphics.setColor(1,1,1,0.9)
  love.graphics.circle("line", x,y,r)
end

function Endgame:draw()
  local w,h = love.graphics.getDimensions()
  love.graphics.clear(0.06,0.06,0.08,1)
  self.app:setFont("large")
  love.graphics.setColor(1,1,1,1)
  love.graphics.printf("Leaderboard", 0, 30, w, "center")

  local board = (self.data and self.data.leaderboard) or {}
  if #board == 0 then
    self.app:setFont("small")
    love.graphics.setColor(0.8,0.8,0.8,1)
    love.graphics.printf("No match data.", 0, 120, w, "center")
  else
    local y = 110 - self.scroll
    local rowH = 64
    love.graphics.setScissor(60,100,w-120,h-190)
    for i,entry in ipairs(board) do
      if y > 40 and y < h-80 then
        if entry.winner then love.graphics.setColor(0.2,0.25,0.15,1)
        else love.graphics.setColor(0.13,0.13,0.17,1) end
        love.graphics.rectangle("fill", 80, y, w-160, rowH-6, 6,6)

        self.app:setFont("medium")
        love.graphics.setColor(entry.winner and {1,0.9,0.4,1} or {0.9,0.9,0.9,1})
        love.graphics.print("#"..i, 95, y+14)

        drawAvatar(170, y+29, 22, entry)

        self.app:setFont("small")
        love.graphics.setColor(1,1,1,1)
        local name = entry.name or "Unknown"
        if #name > 30 then name = name:sub(1,30).."..." end
        love.graphics.print(name, 210, y+10)
        love.graphics.setColor(0.75,0.75,0.8,1)
        love.graphics.print("Survival: " .. util.formatTime(entry.survivalTime or 0), 210, y+32)

        if entry.winner then
          love.graphics.setColor(1,0.85,0.3,1)
          love.graphics.print("WINNER", w-260, y+20)
        else
          love.graphics.setColor(0.7,0.5,0.5,1)
          love.graphics.print("Eliminated", w-260, y+20)
        end
      end
      y = y + rowH
    end
    love.graphics.setScissor()
  end

  for _,b in ipairs(self.buttons) do b:draw() end
end

function Endgame:mousepressed(x,y,b) for _,btn in ipairs(self.buttons) do if btn:mousepressed(x,y,b) then return end end end
function Endgame:wheelmoved(dx,dy) self.scroll = math.max(0, self.scroll - dy*30) end

return Endgame
