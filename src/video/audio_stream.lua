-- Runs in a love.thread. Spawns ffmpeg to extract audio PCM and pushes chunks.
local args = ...
require("love.timer")

local cmd = args.cmd
local chunkBytes = args.chunkBytes or 8192 -- bytes per chunk (must be multiple of frame size: channels * bytesPerSample)
local channel = love.thread.getChannel(args.channelName)
local control = love.thread.getChannel(args.controlName)
local dbgPath = (os.getenv("TMPDIR") or "/tmp") .. "/marbles-smash-ffmpeg-audio-" .. tostring(args.channelName) .. ".dbg"

local function dbg(msg)
  local f = io.open(dbgPath, "a")
  if f then f:write(string.format("%.3f %s\n", love.timer.getTime(), tostring(msg))); f:close() end
end

pcall(os.remove, dbgPath)
dbg("start chunkBytes=" .. tostring(chunkBytes))

local function startProcess()
  local ok, f = pcall(io.popen, cmd, "r")
  if not ok then return nil, tostring(f) end
  if not f then return nil, "io.popen returned nil" end
  return f
end

local function readExact(proc, n)
  local chunks = {}
  local got = 0
  while got < n do
    local need = n - got
    local data = proc:read(need)
    if not data then
      if got == 0 then return nil, "eof" end
      return nil, "short:" .. tostring(got)
    end
    local dl = #data
    if dl == 0 then
      if got == 0 then return nil, "eof0" end
      return nil, "short0:" .. tostring(got)
    end
    chunks[#chunks+1] = data
    got = got + dl
    if got < n then
      local msg = control:pop()
      if msg == "stop" then return nil, "stop" end
    end
  end
  if #chunks == 1 then return chunks[1] end
  return table.concat(chunks)
end

local proc, spawnErr = startProcess()
if not proc then
  dbg("spawn failed: " .. tostring(spawnErr))
  channel:push({type="error", message="failed to spawn ffmpeg audio: " .. tostring(spawnErr or "unknown")})
  return
end

dbg("spawned")
channel:push({type="status", message="started"})

local chunksPushed = 0
local lastReport = love.timer.getTime()

while true do
  local stopRequested = false
  while true do
    local msg = control:pop()
    if not msg then break end
    if msg == "stop" then
      dbg("stop msg")
      stopRequested = true
      break
    end
  end
  if stopRequested then break end

  local data, err = readExact(proc, chunkBytes)
  if not data then
    dbg("read fail err=" .. tostring(err))
    if err == "stop" then break end
    channel:push({type="status", message="read:" .. tostring(err)})
    pcall(function() proc:close() end)
    for _=1,20 do
      local m = control:pop()
      if m == "stop" then proc=nil; goto done end
      love.timer.sleep(0.1)
    end
    proc, spawnErr = startProcess()
    if not proc then
      dbg("restart failed: " .. tostring(spawnErr))
      channel:push({type="error", message="failed to restart ffmpeg audio: " .. tostring(spawnErr or "unknown")})
      love.timer.sleep(1.0)
    else
      dbg("restarted")
      chunksPushed = 0
      channel:push({type="status", message="restarted"})
    end
  else
    chunksPushed = chunksPushed + 1
    -- Cap queue to avoid unbounded memory if main thread stalls
    local n = channel:getCount()
    if n < 200 then
      channel:push({type="audio", data=data})
    end
    local now = love.timer.getTime()
    if now - lastReport >= 2.0 then
      channel:push({type="status", message="audio " .. chunksPushed .. "ch/2s q=" .. channel:getCount()})
      chunksPushed = 0
      lastReport = now
    end
  end
end

::done::
pcall(function() if proc then proc:close() end end)
dbg("done")
channel:push({type="status", message="stopped"})
