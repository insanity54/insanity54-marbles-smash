-- Runs in a love.thread. Spawns ffmpeg and pushes raw frames.
local args = ...
require("love.timer")

local cmd = args.cmd
local frameBytes = args.width * args.height * args.channels
local channel = love.thread.getChannel(args.channelName)
local control = love.thread.getChannel(args.controlName)
local dbgPath = (os.getenv("TMPDIR") or "/tmp") .. "/marbles-smash-ffmpeg-" .. tostring(args.channelName) .. ".dbg"

local function dbg(msg)
  local f = io.open(dbgPath, "a")
  if f then f:write(string.format("%.3f %s\n", love.timer.getTime(), tostring(msg))); f:close() end
end

pcall(os.remove, dbgPath)
dbg("start frameBytes=" .. tostring(frameBytes))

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
  channel:push({type="error", message="failed to spawn ffmpeg: " .. tostring(spawnErr or "unknown")})
  return
end

dbg("spawned")
channel:push({type="status", message="started"})

local frames = 0
local lastReport = love.timer.getTime()
local lastFrameReport = love.timer.getTime()
local paused = false

while true do
  -- Drain all pending control messages
  local stopRequested = false
  while true do
    local msg = control:pop()
    if not msg then break end
    if msg == "stop" then 
      dbg("stop msg")
      stopRequested = true
      break 
    end
    if msg == "pause" then paused = true end
    if msg == "resume" then paused = false end
  end
  if stopRequested then break end
  
  if paused then
    love.timer.sleep(0.01)
    goto continue
  end

  local data, err = readExact(proc, frameBytes)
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
      channel:push({type="error", message="failed to restart ffmpeg: " .. tostring(spawnErr or "unknown")})
      love.timer.sleep(1.0)
    else
      dbg("restarted")
      frames = 0
      channel:push({type="status", message="restarted"})
    end
  else
    frames = frames + 1
    if frames <= 3 or (love.timer.getTime() - lastFrameReport >= 2.0) then
      dbg("frame " .. frames)
      lastFrameReport = love.timer.getTime()
    end

    -- Hard cap only if the main thread has stalled; report what we had to drop
    -- so the HUD's drop counter stays honest.
    local limit = args.maxChannelFrames or 240
    local n = channel:getCount()
    if n > limit then
      local dropped = 0
      while n > limit do
        channel:pop()
        n = n - 1
        dropped = dropped + 1
      end
      if dropped > 0 then channel:push({type="drop", count=dropped}) end
    end
    channel:push({type="frame", data=data, w=args.width, h=args.height, channels=args.channels})

    local now = love.timer.getTime()
    if now - lastReport >= 2.0 then
      channel:push({type="status", message="streaming " .. frames .. "fr/2s"})
      frames = 0
      lastReport = now
    end
  end
  
  ::continue::
end

::done:: 

pcall(function() if proc then proc:close() end end)
dbg("done")
channel:push({type="status", message="stopped"})