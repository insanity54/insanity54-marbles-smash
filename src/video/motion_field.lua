local util = require("lib.util")

local ffiOk, ffi = pcall(require, "ffi")
if ffiOk then pcall(ffi.cdef, [[ typedef unsigned char uint8_t; ]]) end

local MotionField = {}
MotionField.__index = MotionField

function MotionField.new(w, h, cellSize, cfg)
  local self = setmetatable({}, MotionField)
  self.w, self.h = w, h
  self.cellSize = cellSize or 16
  self.cols = math.max(1, math.floor(w / self.cellSize))
  self.rows = math.max(1, math.floor(h / self.cellSize))
  self.prev = nil
  self.curr = nil
  if ffiOk then
    local n = w * h
    self._bufA = ffi.new("uint8_t[?]", n)
    self._bufB = ffi.new("uint8_t[?]", n)
    self.curr = self._bufA
    self.prev = nil
  end
  self.vx = {}
  self.vy = {}
  self.smoothVx = {}
  self.smoothVy = {}
  for i=1,self.cols*self.rows do self.vx[i]=0; self.vy[i]=0; self.smoothVx[i]=0; self.smoothVy[i]=0 end
  self.lastMs = 0
  self.attacks = {}
  self.attackDuration = 0.3
  self.attackThreshold = cfg.attackThreshold or 5.0
  self.attackExtremeFactor = cfg.attackHitboxRarity or 0.5
  self.attackHitboxFactor = cfg.attackHitboxSize or 0.2
  self.attackMinArea = cfg.attackMinArea or 500.0
  return self
end

local function clampi(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function MotionField:update(bytes, dt)
  if not bytes then return end
  local w,h,cs = self.w,self.h,self.cellSize
  local t0 = love.timer.getTime()

  if ffiOk then
    local nextBuf = (self.curr == self._bufA) and self._bufB or self._bufA
    local prevBuf = self.curr
    if type(bytes) == "string" then
      ffi.copy(nextBuf, ffi.cast("const uint8_t*", bytes), w*h)
    else
      ffi.copy(nextBuf, bytes, w*h)
    end
    self.prev = prevBuf
    self.curr = nextBuf
    if not self._hasPrev then
      self._hasPrev = true
      self.lastMs = (love.timer.getTime() - t0) * 1000
      return
    end
  else
    self.prev = self.curr
    self.curr = bytes
    if not self.prev or not self.curr then return end
  end

  local search = 3
  local step = 4
  local maxV = 200
  local alpha = 0.35
  local cols, rows = self.cols, self.rows
  local prev, curr = self.prev, self.curr
  local invDt = 1 / math.max(dt, 1/60)

  for cy = 0, rows-1 do
    local y0 = cy * self.cellSize
    local yMax = self.h - 1
    local yEnd = y0 + self.cellSize - 1
    if yEnd > yMax then yEnd = yMax end
    for cx = 0, cols-1 do
      local x0 = cx * self.cellSize
      local xMax = self.w - 1
      local xEnd = x0 + self.cellSize - 1
      if xEnd > xMax then xEnd = xMax end
      local bestDx, bestDy, bestSad = 0, 0, 2147483647

      for dy = -search, search do
        for dx = -search, search do
          local sad = 0
          for y = y0, yEnd, step do
            local py = y + dy
            if py < 0 then py = 0 elseif py > yMax then py = yMax end
            local rowCur = y * self.w
            local rowPrev = py * self.w
            for x = x0, xEnd, step do
              local px = x + dx
              if px < 0 then px = 0 elseif px > self.w - 1 then px = xMax end
              local a = curr[rowCur + x]
              local b = prev[rowPrev + px]
              local d = a - b
              if d < 0 then d = -d end
              sad = sad + d
            end
          end
          if sad < bestSad then bestSad, bestDx, bestDy = sad, dx, dy end
        end
      end

      local idx = cy * self.cols + cx + 1
      local vx, vy = 0, 0
      local motionMag = math.abs(bestDx) + math.abs(bestDy)
      if bestSad >= 5 and motionMag > 0 then
        vx = -bestDx * invDt
        vy = -bestDy * invDt
        if vx > maxV then vx = maxV elseif vx < -maxV then vx = -maxV end
        if vy > maxV then vy = maxV elseif vy < -maxV then vy = -maxV end
      end
      self.vx[idx] = vx
      self.vy[idx] = vy
      self.smoothVx[idx] = self.smoothVx[idx] + (vx - self.smoothVx[idx]) * alpha
      self.smoothVy[idx] = self.smoothVy[idx] + (vy - self.smoothVy[idx]) * alpha
    end
  end

  self.lastMs = (love.timer.getTime() - t0) * 1000
  self:_updateAttacks()
end

-- Connected-components (flood fill) on a binary mask.
-- Returns list of {x,y,w,h,area} for components with area >= minArea.
local function connectedComponents(mask, w, h, minArea)
  local visited = {}
  local comps = {}
  local idx = 0
  local function qidx(x,y) return y*w+x+1 end
  for y=0,h-1 do
    for x=0,w-1 do
      local i = qidx(x,y)
      if mask[i] and not visited[i] then
        -- BFS flood fill
        local queue = {{x=x,y=y}}
        visited[i] = true
        local minX,maxX,minY,maxY = x,x,y,y
        local area = 0
        while #queue > 0 do
          local cur = table.remove(queue, 1)
          area = area + 1
          if cur.x < minX then minX = cur.x end
          if cur.x > maxX then maxX = cur.x end
          if cur.y < minY then minY = cur.y end
          if cur.y > maxY then maxY = cur.y end
          for _,dir in ipairs({{dx=-1,dy=0},{dx=1,dy=0},{dx=0,dy=-1},{dx=0,dy=1}}) do
            local nx, ny = cur.x+dir.dx, cur.y+dir.dy
            if nx>=0 and nx<w and ny>=0 and ny<h then
              local ni = qidx(nx,ny)
              if mask[ni] and not visited[ni] then
                visited[ni] = true
                queue[#queue+1] = {x=nx,y=ny}
              end
            end
          end
        end
        if area >= minArea then
          comps[#comps+1] = {x=minX,y=minY,w=maxX-minX+1,h=maxY-minY+1,area=area}
        end
      end
    end
  end
  return comps
end

function MotionField:_updateAttacks()
  local t = love.timer.getTime()
  local w,h = self.w,self.h
  local prev,curr = self.prev,self.curr
  if not prev or not curr then return end

  -- Frame differencing: absdiff(prev, curr) -> binary threshold at 25
  local mask = {}
  local total = w*h
  for i=1,total do
    local d = curr[i] - prev[i]
    if d < 0 then d = -d end
    mask[i] = (d >= 25)  -- THRESH_BINARY at 25
  end

  -- Dilate once (4-neighbor) to merge nearby motion pixels
  local dilated = {}
  for i=1,total do dilated[i] = false end
  for y=0,h-1 do
    for x=0,w-1 do
      local i = y*w+x+1
      local hit = mask[i]
      if not hit then
        local nx = x-1; if nx>=0 and mask[y*w+nx+1] then hit = true end
        local nx2 = x+1; if not hit and nx2<w and mask[y*w+nx2+1] then hit = true end
        local ny = y-1; if not hit and ny>=0 and mask[ny*w+x+1] then hit = true end
        local ny2 = y+1; if not hit and ny2<h and mask[ny2*w+x+1] then hit = true end
      end
      dilated[i] = hit
    end
  end

  -- Find connected components (contours) with area >= min_area
  local comps = connectedComponents(dilated, w, h, 500)

  -- Create attack hitboxes from component bounding boxes
  local mags = {}
  local maxMag = 0
  for i=1,#self.smoothVx do
    local mag = math.sqrt(self.smoothVx[i]*self.smoothVx[i] + self.smoothVy[i]*self.smoothVy[i])
    mags[i] = mag
    if mag > maxMag then maxMag = mag end
  end

  self.attacks = {}
  for _,c in ipairs(comps) do
    -- rarity threshold: only components whose cell has high motion magnitude
    local cx = math.min(math.floor(c.x / self.cellSize), self.cols-1)
    local cy = math.min(math.floor(c.y / self.cellSize), self.rows-1)
    local ci = cy*self.cols+cx+1
    local cellMag = mags[ci] or 0
    if cellMag > self.attackThreshold and maxMag > self.attackThreshold then
      local rarity = self.attackExtremeFactor
      local maxCellMag = 0
      for i=1,#mags do if mags[i] > maxCellMag then maxCellMag = mags[i] end end
      if maxCellMag > self.attackThreshold and cellMag > maxCellMag * rarity then
        table.insert(self.attacks, {
          x = c.x + c.w/2,
          y = c.y + c.h/2,
          r = math.max(c.w, c.h) * self.attackHitboxFactor / 2,
          expires = t + self.attackDuration,
          mag = cellMag,
        })
      end
    end
  end
  -- cap total attacks
  if #self.attacks > 20 then
    local newAttacks = {}
    for i = #self.attacks - 19, #self.attacks do
      table.insert(newAttacks, self.attacks[i])
    end
    self.attacks = newAttacks
  end
  -- expire old attacks
  local tNow = love.timer.getTime()
  local newAttacks = {}
  for _, a in ipairs(self.attacks) do
    if a.expires > tNow then
      table.insert(newAttacks, a)
    end
  end
  self.attacks = newAttacks
end

function MotionField:sample(screenX, screenY, screenW, screenH)
  local gx = (screenX / screenW) * self.cols
  local gy = (screenY / screenH) * self.rows
  local x0 = clampi(math.floor(gx), 0, self.cols-1)
  local y0 = clampi(math.floor(gy), 0, self.rows-1)
  local x1 = clampi(x0+1, 0, self.cols-1)
  local y1 = clampi(y0+1, 0, self.rows-1)
  local tx = gx - math.floor(gx)
  local ty = gy - math.floor(gy)
  local cols = self.cols
  local svx, svy = self.smoothVx, self.smoothVy
  local i00 = y0*cols+x0+1
  local i10 = y0*cols+x1+1
  local i01 = y1*cols+x0+1
  local i11 = y1*cols+x1+1
  local vx00,vy00=svx[i00],svy[i00]
  local vx10,vy10=svx[i10],svy[i10]
  local vx01,vy01=svx[i01],svy[i01]
  local vx11,vy11=svx[i11],svy[i11]
  local vx0 = vx00 + (vx10-vx00)*tx
  local vx1v= vx01 + (vx11-vx01)*tx
  local vy0 = vy00 + (vy10-vy00)*tx
  local vy1v= vy01 + (vy11-vy01)*tx
  return vx0 + (vx1v-vx0)*ty, vy0 + (vy1v-vy0)*ty
end

function MotionField:drawDebug(screenW, screenH)
  local csx = screenW / self.cols
  local csy = screenH / self.rows
  love.graphics.setColor(0, 1, 0.6, 0.45)
  local svx, svy = self.smoothVx, self.smoothVy
  local cols = self.cols
  for cy = 0, self.rows - 1 do
    for cx = 0, cols - 1 do
      local idx = cy * cols + cx + 1
      local vx, vy = self.smoothVx[idx], self.smoothVy[idx]
      local px = (cx + 0.5) * csx
      local py = (cy + 0.5) * csy
      love.graphics.line(px, py, px + vx * 0.15, py + vy * 0.15)
    end
  end
  -- draw attack hitboxes as red outlines (no fill)
  love.graphics.setColor(1, 0, 0, 1)
  for _, a in ipairs(self.attacks or {}) do
    local ax = (a.x / self.w) * screenW
    local ay = (a.y / self.h) * screenH
    local r = a.r / self.w * screenW
    love.graphics.rectangle("line", ax - r, ay - r, r * 2, r * 2)
  end
end

return MotionField