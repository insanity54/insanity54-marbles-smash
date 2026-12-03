local util = require("lib.util")

local FrameBuffer = {}
FrameBuffer.__index = FrameBuffer

local ffiOk, ffi = pcall(require, "ffi")
if ffiOk then
  pcall(ffi.cdef, [[ typedef unsigned char uint8_t; ]])
end

function FrameBuffer.new(opts)
  local self = setmetatable({}, FrameBuffer)
  self.width = opts.width
  self.height = opts.height
  self.channels = opts.channels or 1 -- 1=gray, 3=rgb, 4=rgba
  self.channelName = opts.channelName
  self.controlName = opts.controlName
  self.cmd = opts.cmd
  self.thread = nil
  self.channel = nil
  self.control = nil
  self.image = nil
  self.imageData = nil
  self.ptr = nil
  self.lastBytes = nil
  self.status = "idle"
  self.threadStatus = ""
  self.errorStatus = nil
  self.restarts = 0
  self.lastFrameTime = 0
  self.fps = 0
  self._fpsCount = 0
  self._fpsTimer = 0
  -- Pacing: HLS delivers frames in bursts (one segment at a time); buffer them
  -- and present at a steady rate instead of dropping the burst.
  self.presentFps = opts.presentFps or 30
  self._presentDt = 1 / self.presentFps
  self._nextPresentAt = nil
  self._queue = {}
  self._maxQueue = opts.maxQueue or 240
  self._primeFrames = opts.primeFrames or 8
  self._primed = false
  -- Counters
  self.framesReceived = 0
  self.framesPresented = 0
  self.droppedFrames = 0
  return self
end

function FrameBuffer:start()
  self:stop()
  -- Use a unique channel name per session to prevent stale frames from a
  -- previous ffmpeg thread bleeding into the new session on rematch.
  self._sessionId = (self._sessionId or 0) + 1
  local session = tostring(self._sessionId)
  self._activeChannelName = self.channelName .. "_" .. session
  self._activeControlName = self.controlName .. "_" .. session
  self.channel = love.thread.getChannel(self._activeChannelName)
  self.control = love.thread.getChannel(self._activeControlName)
  self.channel:clear()
  self.control:clear()
  self._queue = {}
  self._nextPresentAt = 0
  self._primed = false
  self.framesReceived = 0
  self.framesPresented = 0
  self.droppedFrames = 0
  self.errorStatus = nil
  self.restarts = 0
  self.paused = false
  self.thread = love.thread.newThread("src/video/ffmpeg_stream.lua")
  self.thread:start({
    cmd = self.cmd,
    width = self.width,
    height = self.height,
    channels = self.channels,
    channelName = self._activeChannelName,
    controlName = self._activeControlName,
    maxChannelFrames = self._maxQueue,
  })
  self.status = "starting"
end

function FrameBuffer:stop()
  if self.control then self.control:push("stop") end
  if self.thread then
    local t0 = love.timer.getTime()
    while self.thread:isRunning() and (love.timer.getTime() - t0) < 0.5 do
      love.timer.sleep(0.01)
    end
  end
  self.thread = nil
  -- Clear stale channel references so a late-pushing old thread can't
  -- contaminate the next session's queue.
  self.channel = nil
  self.control = nil
  self._queue = {}
  self.paused = false
  self.status = "stopped"
end

-- Pause/resume methods removed entirely; video playback is driven by ffmpeg only.

local function getPtr(imageData)
  if not ffiOk then return nil end
  if imageData.getFFIPointer then
    local ok, p = pcall(imageData.getFFIPointer, imageData)
    if ok and p ~= nil then return p end
  end
  if imageData.getPointer then
    local ok, p = pcall(imageData.getPointer, imageData)
    if ok and p ~= nil then return ffi.cast("uint8_t*", p) end
  end
  return nil
end

function FrameBuffer:_ensureImage(format)
  if self.imageData and self.image and (self.ptr or not ffiOk or self.channels ~= 3) then return true end
  local ok, imgData = pcall(love.image.newImageData, self.width, self.height, format)
  if not ok then self.errorStatus = "imgdata err: " .. tostring(imgData):sub(1,80); return false end
  self.imageData = imgData
  local ok2, img = pcall(love.graphics.newImage, imgData)
  if not ok2 then self.errorStatus = "image err: " .. tostring(img):sub(1,80); return false end
  img:setFilter("linear", "linear")
  self.image = img
  self.ptr = getPtr(self.imageData)
  return true
end

function FrameBuffer:_copyFrame(data, format)
  if self.channels == 4 then
    if self.ptr then
      ffi.copy(self.ptr, ffi.cast("const uint8_t*", data), self.width * self.height * 4)
      self.image:replacePixels(self.imageData)
      return true
    end
    local ok, id = pcall(love.image.newImageData, self.width, self.height, format, data)
    if not ok then self.errorStatus = "imgdata err: " .. tostring(id):sub(1,80); return false end
    self.imageData = id
    self.image:replacePixels(id)
    self.ptr = getPtr(self.imageData)
    return true
  elseif self.channels == 3 then
    if self.ptr then
      local src = ffi.cast("const uint8_t*", data)
      local dst = self.ptr
      local j = 0
      for i = 0, self.width * self.height - 1 do
        local si = i * 3
        dst[j] = src[si]
        dst[j+1] = src[si+1]
        dst[j+2] = src[si+2]
        dst[j+3] = 255
        j = j + 4
      end
      self.image:replacePixels(self.imageData)
      return true
    else
      local rgba = {}
      for i = 1, #data, 3 do
        local r = data:sub(i, i)
        local g = data:sub(i + 1, i + 2)
        local b = data:sub(i + 2, i + 3)
        rgba[#rgba + 1] = r
        rgba[#rgba + 1] = g
        rgba[#rgba + 1] = b
        rgba[#rgba + 1] = "\255"
      end
      local ok, id = pcall(love.image.newImageData, self.width, self.height, format, rgba)
      if not ok then self.errorStatus = "imgdata err: " .. tostring(id):sub(1,80); return false end
      self.imageData = id
      self.image:replacePixels(id)
      self.ptr = getPtr(self.imageData)
      return true
    end
  else
    if self.ptr then
      ffi.copy(self.ptr, ffi.cast("const uint8_t*", data), self.width * self.height)
      self.image:replacePixels(self.imageData)
      return true
    end
  end
end

function FrameBuffer:_presentFrame(data)
  self.lastBytes = data
  self.lastFrameTime = love.timer.getTime()
  local format = self.channels == 1 and "r8" or "rgba8"
  if self:_ensureImage(format) then
    local ok, e = pcall(self._copyFrame, self, data, format)
    if ok and e then
      self.framesPresented = self.framesPresented + 1
      self._fpsCount = self._fpsCount + 1
    elseif not ok then
      self.errorStatus = "frame err: " .. tostring(e)
    end
  end
end

function FrameBuffer:_updateFps(dt)
  self._fpsTimer = self._fpsTimer + dt
  if self._fpsTimer >= 1.0 then
    self.fps = self._fpsCount
    self._fpsCount = 0
    self._fpsTimer = self._fpsTimer - 1.0
  end
end

function FrameBuffer:update(dt)
  if not self.channel then return end
  local err = self.thread and self.thread:getError()
  if err then self.errorStatus = "thread: " .. tostring(err) end

  -- Drain channel into the jitter buffer.
  local msg
  while true do
    msg = self.channel:pop()
    if not msg then break end
    if msg.type == "frame" then
      self.framesReceived = self.framesReceived + 1
      self._queue[#self._queue + 1] = msg.data
    elseif msg.type == "drop" then
      self.droppedFrames = self.droppedFrames + (msg.count or 1)
    elseif msg.type == "error" then
      self.errorStatus = tostring(msg.message)
    elseif msg.type == "status" then
      self.threadStatus = tostring(msg.message)
      if msg.message == "restarted" then self.restarts = self.restarts + 1 end
    end
  end

  local q = self._queue

  -- Hard cap only for pathological backlog (main thread stalled). Normal HLS
  -- bursts stay far below this, so no frames are dropped in steady state.
  local overflow = #q - self._maxQueue
  if overflow > 0 then
    for _ = 1, overflow do table.remove(q, 1) end
    self.droppedFrames = self.droppedFrames + overflow
  end

  -- Present at most one frame per update cycle, paced to match presentFps.
  -- No priming delay: present frames as soon as they arrive, keeping steady
  -- cadence. On underrun we keep the schedule running instead of resetting it.
  local now = love.timer.getTime()
  if #q > 0 then
    while now >= self._nextPresentAt and #q > 0 do
      local data = table.remove(q, 1)
      self:_presentFrame(data)
      self._nextPresentAt = self._nextPresentAt + self._presentDt
      self.framesPresented = self.framesPresented + 1
    end
  else
    -- Underrun: keep the schedule running so playback stays at steady pace.
    self._nextPresentAt = now + self._presentDt
  end

  self:_refreshStatus()
end

function FrameBuffer:_refreshStatus()
  if self.errorStatus then
    self.status = "error: " .. tostring(self.errorStatus):sub(1,80)
  elseif self.image then
    self.status = string.format("streaming %dfps drop=%d", self.fps, self.droppedFrames)
  elseif self.threadStatus ~= "" then
    self.status = self.threadStatus
  else
    self.status = "buffering"
  end
end

function FrameBuffer:hasFrame()
  return self.image ~= nil
end

function FrameBuffer:getAge()
  if self.lastFrameTime == 0 then return math.huge end
  return love.timer.getTime() - self.lastFrameTime
end

function FrameBuffer:getDropCount()
  return self.droppedFrames
end

function getPtr(imageData)
  if not ffiOk then return nil end
  if imageData.getFFIPointer then
    local ok, p = pcall(imageData.getFFIPointer, imageData)
    if ok and p ~= nil then return p end
  end
  if imageData.getPointer then
    local ok, p = pcall(imageData.getPointer, imageData)
    if ok and p ~= nil then return ffi.cast("uint8_t*", p) end
  end
  return nil
end

return FrameBuffer