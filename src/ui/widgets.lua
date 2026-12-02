local util = require("lib.util")

local Widgets = {}

local function pointInRect(px,py,x,y,w,h) return px>=x and px<=x+w and py>=y and py<=y+h end

Widgets.Button = {}
Widgets.Button.__index = Widgets.Button
function Widgets.Button.new(opts)
  return setmetatable({
    x=opts.x or 0, y=opts.y or 0, w=opts.w or 200, h=opts.h or 40,
    label=opts.label or "Button", onClick=opts.onClick, enabled=opts.enabled ~= false,
    hot=false,
  }, Widgets.Button)
end
function Widgets.Button:setPos(x,y,w,h) self.x,self.y,self.w,self.h=x,y,w or self.w,h or self.h end
function Widgets.Button:update(mx,my)
  self.hot = self.enabled and pointInRect(mx,my,self.x,self.y,self.w,self.h)
end
function Widgets.Button:mousepressed(x,y,b)
  if b==1 and self.enabled and pointInRect(x,y,self.x,self.y,self.w,self.h) then
    if self.onClick then self.onClick() end
    return true
  end
end
function Widgets.Button:draw()
  local c = self.enabled and (self.hot and {0.35,0.35,0.45,1} or {0.22,0.22,0.28,1}) or {0.15,0.15,0.18,1}
  love.graphics.setColor(c)
  love.graphics.rectangle("fill", self.x,self.y,self.w,self.h,6,6)
  love.graphics.setColor(0.8,0.8,0.9, self.enabled and 1 or 0.4)
  love.graphics.rectangle("line", self.x,self.y,self.w,self.h,6,6)
  love.graphics.printf(self.label, self.x, self.y + self.h/2 - 8, self.w, "center")
end

Widgets.TextInput = {}
Widgets.TextInput.__index = Widgets.TextInput
function Widgets.TextInput.new(opts)
  return setmetatable({
    x=opts.x or 0,y=opts.y or 0,w=opts.w or 300,h=opts.h or 36,
    text=opts.text or "", placeholder=opts.placeholder or "",
    focused=false, masked=opts.masked or false, label=opts.label,
    onChange=opts.onChange,
  }, Widgets.TextInput)
end
function Widgets.TextInput:setPos(x,y,w,h) self.x,self.y,self.w,self.h=x,y,w or self.w,h or self.h end
function Widgets.TextInput:setFocused(v) self.focused = not not v; if not self.focused then self._selectAll=false end end
function Widgets.TextInput:mousepressed(x,y,b)
  if b==1 then
    local inside = pointInRect(x,y,self.x,self.y,self.w,self.h)
    self:setFocused(inside)
    return inside
  end
end
function Widgets.TextInput:textinput(t)
  if not self.focused then return end
  if self._selectAll then self.text = ""; self._selectAll = false end
  self.text = self.text .. t
  if self.onChange then self.onChange(self.text) end
end
local function utf8Backspace(s)
  local utf8lib = rawget(_G, "utf8") or (require and pcall(require,"utf8") and require("utf8")) or nil
  if utf8lib and utf8lib.offset then
    local byteoffset = utf8lib.offset(s, -1)
    if byteoffset then return string.sub(s, 1, byteoffset - 1) end
    return s
  end
  -- fallback: remove last byte
  if #s > 0 then return string.sub(s, 1, -2) end
  return s
end

function Widgets.TextInput:keypressed(key)
  if not self.focused then return end
  local ctrl = love.keyboard.isDown("lctrl") or love.keyboard.isDown("rctrl")
  if key == "backspace" then
    self.text = utf8Backspace(self.text)
    if self.onChange then self.onChange(self.text) end
    return true
  elseif key == "return" or key == "kpenter" then
    self.focused = false
    return true
  elseif ctrl and key == "a" then
    -- simple select-all behavior: replace on next input/paste by clearing; mark selected
    self._selectAll = true
    return true
  elseif ctrl and key == "v" then
    local clip = love.system.getClipboardText() or ""
    clip = clip:gsub("[\r\n]", "")
    if self._selectAll then self.text = "" end
    self._selectAll = false
    self.text = self.text .. clip
    if self.onChange then self.onChange(self.text) end
    return true
  elseif ctrl and key == "c" then
    love.system.setClipboardText(self.text or "")
    return true
  elseif ctrl and key == "x" then
    love.system.setClipboardText(self.text or "")
    self.text = ""
    self._selectAll = false
    if self.onChange then self.onChange(self.text) end
    return true
  end
  -- any other key cancels select-all
  if key ~= "lctrl" and key ~= "rctrl" then self._selectAll = false end
end
function Widgets.TextInput:draw()
  if self.label then
    love.graphics.setColor(0.8,0.8,0.85,1)
    love.graphics.print(self.label, self.x, self.y - 20)
  end
  love.graphics.setColor(self.focused and {0.18,0.18,0.24,1} or {0.12,0.12,0.16,1})
  love.graphics.rectangle("fill", self.x,self.y,self.w,self.h,4,4)
  love.graphics.setColor(self.focused and {0.6,0.7,1,1} or {0.4,0.4,0.5,1})
  love.graphics.rectangle("line", self.x,self.y,self.w,self.h,4,4)
  local disp = self.text
  if self.masked and #disp > 0 then disp = string.rep("*", math.min(#disp, 32)) end
  if disp == "" and not self.focused then
    love.graphics.setColor(0.5,0.5,0.55,1)
    love.graphics.print(self.placeholder, self.x+8, self.y+9)
  else
    love.graphics.setColor(1,1,1,1)
    local font = love.graphics.getFont()
    local txt = disp
    while font:getWidth(txt) > self.w - 16 and #txt > 0 do txt = txt:sub(2) end
    if self.focused and self._selectAll and #txt > 0 then
      local tw = font:getWidth(txt)
      love.graphics.setColor(0.3,0.5,0.9,0.5)
      love.graphics.rectangle("fill", self.x+8, self.y+7, tw, self.h-14)
      love.graphics.setColor(1,1,1,1)
    end
    love.graphics.print(txt .. (self.focused and ((love.timer.getTime()*2)%1<0.5 and "|" or "") or ""), self.x+8, self.y+9)
  end
end

Widgets.TextArea = {}
Widgets.TextArea.__index = Widgets.TextArea
function Widgets.TextArea.new(opts)
  return setmetatable({
    x=opts.x or 0,y=opts.y or 0,w=opts.w or 400,h=opts.h or 120,
    text=opts.text or "", placeholder=opts.placeholder or "",
    focused=false, label=opts.label, scroll=0,
  }, Widgets.TextArea)
end
function Widgets.TextArea:setPos(x,y,w,h) self.x,self.y,self.w,self.h=x,y,w or self.w,h or self.h end
function Widgets.TextArea:setFocused(v) self.focused = not not v; if not self.focused then self._selectAll=false end end
function Widgets.TextArea:mousepressed(x,y,b)
  if b==1 then
    local inside = pointInRect(x,y,self.x,self.y,self.w,self.h)
    self:setFocused(inside)
    return inside
  end
end
function Widgets.TextArea:textinput(t)
  if not self.focused then return end
  if self._selectAll then self.text = ""; self._selectAll = false end
  self.text = self.text .. t
end
function Widgets.TextArea:keypressed(key)
  if not self.focused then return end
  local ctrl = love.keyboard.isDown("lctrl") or love.keyboard.isDown("rctrl")
  if key == "backspace" then
    self.text = utf8Backspace(self.text)
    return true
  elseif key == "return" or key == "kpenter" then
    self.text = self.text .. "\n"
    return true
  elseif ctrl and key == "a" then
    self._selectAll = true
    return true
  elseif ctrl and key == "v" then
    local clip = love.system.getClipboardText() or ""
    if self._selectAll then self.text = "" end
    self._selectAll = false
    self.text = self.text .. clip
    return true
  elseif ctrl and key == "c" then
    love.system.setClipboardText(self.text or "")
    return true
  elseif ctrl and key == "x" then
    love.system.setClipboardText(self.text or "")
    self.text = ""
    self._selectAll = false
    return true
  end
  if key ~= "lctrl" and key ~= "rctrl" then self._selectAll = false end
end
function Widgets.TextArea:wheelmoved(dx,dy)
  if self.focused then self.scroll = math.max(0, self.scroll - dy*20) end
end
function Widgets.TextArea:draw()
  if self.label then love.graphics.setColor(0.8,0.8,0.85,1); love.graphics.print(self.label, self.x, self.y-20) end
  love.graphics.setColor(self.focused and {0.18,0.18,0.24,1} or {0.12,0.12,0.16,1})
  love.graphics.rectangle("fill", self.x,self.y,self.w,self.h,4,4)
  love.graphics.setColor(self.focused and {0.6,0.7,1,1} or {0.4,0.4,0.5,1})
  love.graphics.rectangle("line", self.x,self.y,self.w,self.h,4,4)
  love.graphics.setScissor(self.x+2,self.y+2,self.w-4,self.h-4)
  if self.text == "" and not self.focused then
    love.graphics.setColor(0.5,0.5,0.55,1)
    love.graphics.printf(self.placeholder, self.x+8, self.y+8-self.scroll, self.w-16, "left")
  else
    love.graphics.setColor(1,1,1,1)
    local disp = self.text .. (self.focused and ((love.timer.getTime()*2)%1<0.5 and "|" or "") or "")
    love.graphics.printf(disp, self.x+8, self.y+8-self.scroll, self.w-16, "left")
  end
  love.graphics.setScissor()
end

Widgets.Toggle = {}
Widgets.Toggle.__index = Widgets.Toggle
function Widgets.Toggle.new(opts)
  return setmetatable({
    x=opts.x or 0, y=opts.y or 0, w=opts.w or 260, h=opts.h or 28,
    label=opts.label or "Toggle", value=not not opts.value,
    onChange=opts.onChange,
  }, Widgets.Toggle)
end
function Widgets.Toggle:setPos(x,y,w,h) self.x,self.y,self.w,self.h=x,y,w or self.w,h or self.h end
function Widgets.Toggle:mousepressed(x,y,b)
  if b==1 and pointInRect(x,y,self.x,self.y,self.w,self.h) then
    self.value = not self.value
    if self.onChange then self.onChange(self.value) end
    return true
  end
end
function Widgets.Toggle:draw()
  local bx,by,bw,bh = self.x, self.y + 2, 44, 24
  love.graphics.setColor(self.value and {0.2,0.55,0.3,1} or {0.25,0.25,0.3,1})
  love.graphics.rectangle("fill", bx,by,bw,bh,12,12)
  love.graphics.setColor(1,1,1,1)
  local kx = self.value and (bx+bw-20) or (bx+4)
  love.graphics.circle("fill", kx+8, by+12, 8)
  love.graphics.setColor(0.9,0.9,0.95,1)
  love.graphics.print(self.label .. (self.value and ": ON" or ": OFF"), self.x + 54, self.y + 5)
end

Widgets.Slider = {}
Widgets.Slider.__index = Widgets.Slider
function Widgets.Slider.new(opts)
  local s = setmetatable({
    x=opts.x or 0,y=opts.y or 0,w=opts.w or 300,h=opts.h or 24,
    min=opts.min or 0,max=opts.max or 1,value=opts.value or 0.5,
    label=opts.label or "", format=opts.format, onChange=opts.onChange, dragging=false
  }, Widgets.Slider)
  s.value = util.clamp(s.value, s.min, s.max)
  return s
end
function Widgets.Slider:setPos(x,y,w,h) self.x,self.y,self.w,self.h=x,y,w or self.w,h or self.h end
function Widgets.Slider:_setFromX(mx)
  local t = util.clamp((mx - self.x) / self.w, 0, 1)
  self.value = self.min + t * (self.max - self.min)
  if self.onChange then self.onChange(self.value) end
end
function Widgets.Slider:mousepressed(x,y,b)
  if b==1 and pointInRect(x,y,self.x,self.y-4,self.w,self.h+8) then self.dragging=true; self:_setFromX(x); return true end
end
function Widgets.Slider:mousereleased(x,y,b) if b==1 then self.dragging=false end end
function Widgets.Slider:mousemoved(x,y) if self.dragging then self:_setFromX(x) end end
function Widgets.Slider:draw()
  local valStr = self.format and self.format(self.value) or string.format("%.2f", self.value)
  love.graphics.setColor(0.85,0.85,0.9,1)
  love.graphics.print(self.label .. ": " .. valStr, self.x, self.y - 20)
  love.graphics.setColor(0.2,0.2,0.25,1)
  love.graphics.rectangle("fill", self.x, self.y+self.h/2-4, self.w, 8, 4,4)
  local t = (self.value - self.min) / (self.max - self.min + 1e-9)
  love.graphics.setColor(0.4,0.6,1,1)
  love.graphics.rectangle("fill", self.x, self.y+self.h/2-4, self.w*t, 8, 4,4)
  love.graphics.setColor(1,1,1,1)
  love.graphics.circle("fill", self.x + self.w*t, self.y+self.h/2, 8)
end

return Widgets
