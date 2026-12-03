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

  -- Create queueable source: buffer for ~2 seconds worth of audio
  local bufferCount = 8
  local ok, src = pcall(love.audio.newQueueableSource, self.sampleRate, self.bitDepth, self.channels, bufferCount)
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
    chunkBytes = 8192, -- ~42ms at 48kHz stereo 16-bit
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

function AudioBuffer:update(dt)
  if not self.channel then return end
  local err = self.thread and self.thread:getError()
  if err then self.errorStatus = "thread: " .. tostring(err) end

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

  -- Ensure playback continues if it was starved and we queued more
  if self.source and not self.source:isPlaying() then
    local queued = self.source:getFreeBufferCount()
    -- getFreeBufferCount returns free buffers; if not all free, we have data
    -- But simpler: just try to play if we have queued buffers
    local ok, playing = pcall(function() return self.source:isPlaying() end)
    if ok and not playing then
      -- Check if there are queued buffers by attempting play
      pcall(function() self.source:play() end)
    end
  end
end

function AudioBuffer:_queueAudio(data)
  if not self.source then return end
  -- QueueableSource needs SoundData. Convert raw PCM bytes to SoundData.
  local bytesPerSample = self.bitDepth / 8
  local frameSize = bytesPerSample * self.channels
  local sampleCount = math.floor(#data / frameSize)
  if sampleCount <= 0 then return end

  local ok, sd = pcall(love.sound.newSoundData, sampleCount, self.sampleRate, self.bitDepth, self.channels)
  if not ok then return end

  -- Fill SoundData from raw PCM bytes
  -- SoundData:setSample takes (i, sampleValue) or (i, channel, sampleValue)
  -- For 16-bit stereo, easier to use getPointer/FFI if available, else slow path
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
      local queued = pcall(function() return self.source:queue(sd) end)
      if queued then
        if not self.source:isPlaying() then
          pcall(function() self.source:play() end)
        end
      end
      return
    end
  end

  -- Slow fallback: set samples individually (16-bit stereo assumed)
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

  local okq = pcall(function() return self.source:queue(sd) end)
  if okq and not self.source:isPlaying() then
    pcall(function() self.source:play() end)
  end
end

return AudioBuffer
