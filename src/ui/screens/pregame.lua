local Widgets = require("src.ui.widgets")

local Pregame = {}

function Pregame.new(app)
  return setmetatable({ app=app, buttons={}, scroll=0 }, {__index=Pregame})
end

function Pregame:enter()
  local w,h = love.graphics.getDimensions()
  self.buttons = {
    Widgets.Button.new{ x=60, y=h-70, w=120, h=44, label="Title", onClick=function() self.app.screenManager:goto("title") end },
    Widgets.Button.new{ x=w-190, y=h-70, w=120, h=44, label="Settings", onClick=function() self.app.screenManager:goto("settings") end },
    Widgets.Button.new{ x=w-360, y=h-70, w=150, h=44, label="Start Match", onClick=function() self:startMatch() end },
  }
  self.cols = math.max(2, math.floor((w - 60) / 220))
  self.cellW = math.floor((w - 120) / self.cols)
  self.cellH = 92
  self.startX = 60
  self.startY = 110
end

function Pregame:startMatch()
  if #self.app.players < 2 then return end
  self.app.screenManager:goto("game", { players = self.app.players })
end

function Pregame:update(dt)
  local mx,my = love.mouse.getPosition()
  for _,b in ipairs(self.buttons) do b:update(mx,my) end
  self.buttons[3].enabled = #self.app.players >= 2
end

function Pregame:wheelmoved(dx,dy)
  self.scroll = math.max(0, self.scroll - dy * 30)
end

local function drawMarblePreview(x,y,r,player)
  love.graphics.setColor(1,1,1,1)
  if player.avatarImage then
    local img = player.avatarImage
    local iw,ih = img:getDimensions()
    local scale = (r*2) / math.min(iw,ih)
    love.graphics.stencil(function() love.graphics.circle("fill", x,y,r) end, "replace", 1)
    love.graphics.setStencilTest("greater", 0)
    love.graphics.draw(img, x, y, 0, scale, scale, iw/2, ih/2)
    for i=r,0,-1 do
      local t=i/r
      love.graphics.setColor(0,0,0, (1-t)*0.55)
      love.graphics.circle("line", x,y,i)
    end
    love.graphics.setStencilTest()
  else
    love.graphics.setColor(0.3,0.3,0.35,1)
    love.graphics.circle("fill", x,y,r)
  end
  love.graphics.setColor(1,1,1,0.9)
  love.graphics.circle("line", x,y,r)
end

function Pregame:draw()
  local w,h = love.graphics.getDimensions()
  love.graphics.clear(0.07,0.07,0.09,1)
  self.app:setFont("medium")
  love.graphics.setColor(1,1,1,1)
  love.graphics.print("Pre-Game Lineup", 60, 36)
  self.app:setFont("small")
  love.graphics.setColor(0.75,0.75,0.8,1)
  love.graphics.print("Players: " .. #self.app.players .. "  (need at least 2). Fetched from Settings.", 60, 72)

  local cols = self.cols
  local cellW, cellH = self.cellW, self.cellH
  local startX, startY = self.startX, self.startY - self.scroll
  local nameX = 78
  local textW = cellW - nameX - 6

  love.graphics.setScissor(0, 100, w, h - 180)
  for i,p in ipairs(self.app.players) do
    local col = (i-1) % cols
    local row = math.floor((i-1)/cols)
    local x = startX + col*cellW
    local y = startY + row*cellH
    if y > -cellH and y < h then
      love.graphics.setColor(0.14,0.14,0.18,1)
      love.graphics.rectangle("fill", x, y, cellW-10, cellH-8, 6,6)
      drawMarblePreview(x+40, y+42, 26, p)

      self.app:setFont("small")
      love.graphics.setColor(1,1,1,1)
      local name = p.username or "Unknown"
      -- truncate to fit cell width (approx char width)
      local maxChars = math.max(4, math.floor(textW / 9))
      if #name > maxChars then name = name:sub(1,maxChars-2)..".." end
      love.graphics.print(name, x+nameX, y+14)

      self.app:setFont("tiny")
      love.graphics.setColor(0.7,0.7,0.75,1)
      local comment = p.comment_text or ""
      love.graphics.printf(comment, x+nameX, y+38, textW, "left")
    end
  end
  love.graphics.setScissor()
  self.app:setFont("small")

  if #self.app.players < 2 then
    love.graphics.setColor(1,0.6,0.6,1)
    love.graphics.print("Fetch players in Settings before starting.", 60, h-100)
  end
  for _,b in ipairs(self.buttons) do b:draw() end
end

function Pregame:mousepressed(x,y,b) for _,btn in ipairs(self.buttons) do if btn:mousepressed(x,y,b) then return end end end

return Pregame