-- AudioBuffer: receives PCM audio chunks from ffmpeg thread and plays them
-- via a LÖVE QueueableSource.

local AudioBuffer = {}
AudioBuffer.__index = AudioBuffer

function AudioBuffer.new(opts)
  local self = setmetatable({}, AudioBuffer)
  self.sampleRate = opts.sampleRate or 48000
  self.bitDepth = opts.bitDepth or 16
  self.channels = opts.channels or 2
  self.channelName = opts.channelName
  self.controlName = opts.controlName
  self.cmd = opts.cmd
  self.thread = nil
  self.channel = nil
  self.control = nil
  self.source = nil
  self.status = "idle"
  self.errorStatus = nil
  self.volume = opts.volume or 1.0
  self.muted = false
  self._sessionId = 0
  self._pending = {}
  self._bufferCount = 16
  self._prebuffer = 4
  self._playing = false
  return self
end

function AudioBuffer:start()
  self:stop()
  self._sessionId = (self._sessionId or 0) + 1
  local session = tostring(self._sessionId)
  self._activeChannelName = self.channelName .. "_" .. session
  self._activeControlName = self.controlName .. "_" .. session

  self.channel = love.thread.getChannel(self._activeChannelName)
  self.control = love.thread.getChannel(self._activeControlName)
  self.channel:clear()
  self.control:clear()
  self.errorStatus = nil
  self._pending = {}
  self._playing = false

  local ok, src = pcall(love.audio.newQueueableSource, self.sampleRate, self.bitDepth, self.channels, self._bufferCount)
  if not ok then
    self.errorStatus = "audio source: " .. tostring(src)
    self.status = "error"
    return
  end
  self.source = src
  self.source:setVolume(self.muted and 0 or self.volume)

  self.thread = love.thread.newThread("src/video/audio_stream.lua")
  self.thread:start({
    cmd = self.cmd,
    channelName = self._activeChannelName,
    controlName = self._activeControlName,
    chunkBytes = 16384, -- ~85ms at 48kHz stereo 16-bit
  })
  self.status = "starting"
end

function AudioBuffer:stop()
  if self.control then self.control:push("stop") end
  if self.thread then
    local t0 = love.timer.getTime()
    while self.thread:isRunning() and (love.timer.getTime() - t0) < 0.5 do
      love.timer.sleep(0.01)
    end
  end
  self.thread = nil
  if self.source then
    pcall(function() self.source:stop() end)
    self.source = nil
  end
  self.channel = nil
  self.control = nil
  self._pending = {}
  self._playing = false
  self.status = "stopped"
end

function AudioBuffer:setVolume(v)
  self.volume = math.max(0, math.min(1, v))
  if self.source then
    self.source:setVolume(self.muted and 0 or self.volume)
  end
end

function AudioBuffer:setMuted(m)
  self.muted = not not m
  if self.source then
    self.source:setVolume(self.muted and 0 or self.volume)
  end
end

function AudioBuffer:toggleMute()
  self:setMuted(not self.muted)
  return self.muted
end

function AudioBuffer:_queuedBufferCount()
  if not self.source then return 0 end
  local ok, free = pcall(self.source.getFreeBufferCount, self.source)
  if not ok or type(free) ~= "number" then return 0 end
  return self._bufferCount - free
end

function AudioBuffer:_feedPending()
  if not self.source then return end
  while #self._pending > 0 do
    local okFree, free = pcall(self.source.getFreeBufferCount, self.source)
    if not okFree or not free or free <= 0 then break end
    local sd = table.remove(self._pending, 1)
    local okQ, queued = pcall(self.source.queue, self.source, sd)
    if not okQ or not queued then
      table.insert(self._pending, 1, sd)
      break
    end
  end

  -- Start playback once we have enough buffered, or resume after underrun
  local queuedCount = self:_queuedBufferCount()
  local okPlaying, isPlaying = pcall(self.source.isPlaying, self.source)
  local playing = okPlaying and isPlaying
  if not playing and queuedCount >= self._prebuffer then
    pcall(self.source.play, self.source)
  end
end

function AudioBuffer:update(dt)
  if not self.channel then return end
  local err = self.thread and self.thread:getError()
  if err then self.errorStatus = "thread: " .. tostring(err) end

  -- First, try to flush any pending buffers
  self:_feedPending()

  local msg
  while true do
    msg = self.channel:pop()
    if not msg then break end
    if msg.type == "audio" then
      self:_queueAudio(msg.data)
    elseif msg.type == "error" then
      self.errorStatus = tostring(msg.message)
    elseif msg.type == "status" then
      self.status = tostring(msg.message)
    end
  end

  -- Feed again after draining channel
  self:_feedPending()
end

function AudioBuffer:_makeSoundData(data)
  local bytesPerSample = self.bitDepth / 8
  local frameSize = bytesPerSample * self.channels
  local sampleCount = math.floor(#data / frameSize)
  if sampleCount <= 0 then return nil end

  local ok, sd = pcall(love.sound.newSoundData, sampleCount, self.sampleRate, self.bitDepth, self.channels)
  if not ok or not sd then return nil end

  local ffiOk, ffi = pcall(require, "ffi")
  if ffiOk then
    local okPtr, ptr = pcall(function() return sd:getFFIPointer() end)
    if not okPtr or not ptr then
      okPtr, ptr = pcall(function()
        local p = sd:getPointer()
        return p and ffi.cast("uint8_t*", p) or nil
      end)
    end
    if okPtr and ptr then
      ffi.copy(ptr, ffi.cast("const uint8_t*", data), sampleCount * frameSize)
      return sd
    end
  end

  -- Slow fallback
  if self.bitDepth == 16 and self.channels == 2 then
    local byte = string.byte
    for i = 0, sampleCount - 1 do
      local off = i * 4 + 1
      local l1, l2, r1, r2 = byte(data, off, off + 3)
      if not r2 then break end
      local l = l1 + l2 * 256
      if l >= 32768 then l = l - 65536 end
      local r = r1 + r2 * 256
      if r >= 32768 then r = r - 65536 end
      sd:setSample(i, 1, l / 32768)
      sd:setSample(i, 2, r / 32768)
    end
  elseif self.bitDepth == 16 and self.channels == 1 then
    local byte = string.byte
    for i = 0, sampleCount - 1 do
      local off = i * 2 + 1
      local lo, hi = byte(data, off, off + 1)
      if not hi then break end
      local s = lo + hi * 256
      if s >= 32768 then s = s - 65536 end
      sd:setSample(i, s / 32768)
    end
  end
  return sd
end

function AudioBuffer:_queueAudio(data)
  if not self.source then return end
  local sd = self:_makeSoundData(data)
  if not sd then return end

  local okFree, free = pcall(self.source.getFreeBufferCount, self.source)
  if okFree and free and free > 0 and #self._pending == 0 then
    local okQ, queued = pcall(self.source.queue, self.source, sd)
    if okQ and queued then
      local queuedCount = self:_queuedBufferCount()
      local okPlaying, isPlaying = pcall(self.source.isPlaying, self.source)
      if (not okPlaying or not isPlaying) and queuedCount >= self._prebuffer then
        pcall(self.source.play, self.source)
      end
      return
    end
  end

  -- Queue full or pending backlog: keep it for later
  self._pending[#self._pending + 1] = sd
  -- Cap pending to avoid unbounded growth (drop oldest if way behind)
  local maxPending = 64
  if #self._pending > maxPending then
    local drop = #self._pending - maxPending
    for _ = 1, drop do table.remove(self._pending, 1) end
  end
end

return AudioBuffer
