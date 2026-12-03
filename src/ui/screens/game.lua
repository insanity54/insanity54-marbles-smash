local Match = require("src.game.match")
local MotionField = require("src.video.motion_field")
local util = require("lib.util")
local ffiOk, ffi = pcall(require, "ffi")
local Explosion = require("src.game.explosion")
local FrameBuffer = require("src.video.frame_buffer")
local AudioBuffer = require("src.video.audio_buffer")

local Game = {}
Game.__index = Game

function Game.new(app)
  return setmetatable({ app=app, match=nil, motion=nil, displayBuf=nil, audioBuf=nil, paused=false }, {__index=Game})
end

function Game:enter(params)
  local cfg = self.app.config
  local W,H = love.graphics.getDimensions()
  local players = params.players or self.app.players
  self.match = Match.new(players, cfg, W, H)
  self.paused = false
  self.showDebug = cfg.motionDebug or false

  self.match.onEliminate = function(e)
    self.app:playSound("death")
  end

  self.motion = MotionField.new(160, 90, 16, cfg)
  local streamUrl = util.trim(cfg.playlistUrl or cfg.rtmpUrl or "")
  self.streamUrl = streamUrl
  self.displayBuf = nil
  self.audioBuf = nil
  self.streamError = nil
  self._motionBytes = nil
  self._motionW, self._motionH = 160, 90
  self.ffmpegAudioLog = (os.getenv("TMPDIR") or "/tmp") .. "/marbles-smash-ffmpeg-audio.err"
  self.ffmpegErrLog = (os.getenv("TMPDIR") or "/tmp") .. "/marbles-smash-ffmpeg-display.err"

  if streamUrl ~= "" then
    local dispW,dispH = 720,480 -- match source stream resolution (720x480)
    local dispCmd = string.format(
      "ffmpeg -loglevel warning -fflags nobuffer -flags low_delay -analyzeduration 2000000 -probesize 2000000 -reconnect 1 -reconnect_streamed 1 -reconnect_delay_max 5 -i %s -vf fps=30 -f rawvideo -pix_fmt rgba - 2>%s",
      util.shellQuote(streamUrl),
      util.shellQuote(self.ffmpegErrLog)
    )
    self.displayBuf = FrameBuffer.new{ width=dispW, height=dispH, channels=4, channelName="vid_disp", controlName="vid_disp_ctl", cmd=dispCmd }
    self.displayBuf:start()

    local audioCmd = string.format(
      "ffmpeg -loglevel warning -fflags nobuffer -flags low_delay -analyzeduration 2000000 -probesize 2000000 -reconnect 1 -reconnect_streamed 1 -reconnect_delay_max 5 -i %s -vn -ac 2 -ar 48000 -f s16le - 2>%s",
      util.shellQuote(streamUrl),
      util.shellQuote(self.ffmpegAudioLog)
    )
    self.audioBuf = AudioBuffer.new{ sampleRate=48000, bitDepth=16, channels=2, channelName="vid_audio", controlName="vid_audio_ctl", cmd=audioCmd, volume=(cfg.volume or 1.0) }
    self.audioBuf:start()
  end
end

function Game:leave()
  if self.displayBuf then self.displayBuf:stop() end
  if self.audioBuf then self.audioBuf:stop() end
end

function Game:update(dt)
  if self.displayBuf then
    self.displayBuf:update(dt)
  end
  if self.audioBuf then
    self.audioBuf:update(dt)
  end
  if self.displayBuf then
    -- Motion is always on: derive grayscale from the displayed frame so only
    -- one ffmpeg decode is needed.
    local bytes = self.displayBuf.lastBytes
    if bytes and bytes ~= self._motionBytes and self.displayBuf.channels == 4 then
      self._motionBytes = bytes
      local mw,mh = self._motionW, self._motionH
      local dw,dh = self.displayBuf.width, self.displayBuf.height
      local need = mw * mh
      if ffiOk then
        if not self._grayBuf or self._grayBufSize ~= need then
          self._grayBuf = ffi.new("uint8_t[?]", need)
          self._grayBufSize = need
        end
        local src = ffi.cast("const uint8_t*", bytes)
        local dst = self._grayBuf
        local di = 0
        for y=0,mh-1 do
          local sy = math.floor(y * dh / mh)
          local rowOff = sy * dw * 4
          for x=0,mw-1 do
            local sx = math.floor(x * dw / mw)
            local si = rowOff + sx*4
            dst[di] = math.floor(src[si]*0.299 + src[si+1]*0.587 + src[si+2]*0.114)
            di = di + 1
          end
        end
        self.motion:update(ffi.string(dst, need), dt)
      else
        local t = {}
        local byte, char = string.byte, string.char
        for y=0,mh-1 do
          local sy = math.floor(y * dh / mh)
          local rowOff = sy * dw * 4
          for x=0,mw-1 do
            local sx = math.floor(x * dw / mw)
            local i = rowOff + sx*4 + 1
            local r,g,b = byte(bytes, i, i+2)
            t[#t+1] = char(math.floor(r*0.299 + g*0.587 + b*0.114))
          end
        end
        self.motion:update(table.concat(t), dt)
      end
    end
  end

  if not self.paused and self.match then
    self.match:update(dt, self.motion)
    if self.match.state == "finished" then
      self.app.lastMatch = {
        eliminationOrder = self.match.eliminationOrder,
        leaderboard = self.match.leaderboard,
        winner = self.match.winner,
        totalPlayers = self.match.totalPlayers,
      }
      self.app.screenManager:goto("endgame", self.app.lastMatch)
    end
  end
end

function Game:draw()
  local W,H = love.graphics.getDimensions()

  -- video background
  if self.displayBuf and self.displayBuf.image then
    local img = self.displayBuf.image
    local iw,ih = img:getDimensions()
    local sx = W / iw
    local sy = H / ih
    local s = math.min(sx, sy)
    local dx = (W - iw*s) / 2
    local dy = (H - ih*s) / 2
    love.graphics.setColor(1,1,1,1)
    love.graphics.draw(img, dx, dy, 0, s, s)
  elseif self.streamError then
    love.graphics.setColor(1,1,1,1)
    love.graphics.printf(self.streamError, W/2 - 200, H/2 - 12, 400, "center")
  end

  -- match (marbles, orbiter, explosions)
  if self.match then
    local bgImage = self.displayBuf and self.displayBuf.image or nil
    self.match:draw(bgImage, self.motion, self.showDebug)
  end

  -- debug overlay info
  if self.showDebug then
    local mms = self.motion and self.motion.lastMs or 0
    local age = self.displayBuf and self.displayBuf:getAge() or 0
    local drops = self.displayBuf and self.displayBuf:getDropCount() or 0
    love.graphics.setColor(1,1,1,0.8)
    love.graphics.print(string.format("Motion: %.1fms  age:%.2fs  drop:%d", mms, age, drops), W-352, 34)
    local pv = self.paused and "PAUSED" or "PLAYING"
    love.graphics.print("Game state: " .. pv, W-352, 52)
    love.graphics.print("M: audio toggle  +/-: volume  P: pause", W-352, 70)
  end

  if self.paused then
    love.graphics.setColor(1,1,1,1)
    love.graphics.printf("PAUSED", 0,H/2-12,W,"center")
  end
end

function Game:keypressed(key)
  if key == "escape" then
    self.app.screenManager:goto("settings")
  elseif key == "d" then
    self.showDebug = not self.showDebug
  elseif key == "p" then
    self.paused = not self.paused
  elseif key == "m" then
    if self.audioBuf then self.audioBuf:toggleMute() end
  elseif key == "=" or key == "+" or key == "kp+" then
    if self.audioBuf then self.audioBuf:setVolume(self.audioBuf.volume + 0.1) end
  elseif key == "-" or key == "kp-" then
    if self.audioBuf then self.audioBuf:setVolume(self.audioBuf.volume - 0.1) end
  elseif key == "a" and self.motion then
    -- manual attack for testing: spawn a test attack hitbox at center
    local cx, cy = self.motion.cols / 2, self.motion.rows / 2
    local ax = cx * self.motion.cellSize
    local ay = cy * self.motion.cellSize
    table.insert(self.motion.attacks, {
      x = ax, y = ay, r = self.motion.cellSize * 0.8,
      expires = love.timer.getTime() + self.motion.attackDuration,
      mag = 100.0,
    })
    print("[DEBUG] Manual attack spawned at center")
  end
end

function Game:textinput(t)
  -- pass through to match if needed
end

return Game
