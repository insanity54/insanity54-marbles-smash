local sr = 44100
local len = math.floor(sr * 0.5)  -- 0.5 seconds of sound
local sd = love.sound.newSoundData(len, sr, 16, 1)
for i = 0, len - 1 do
  local t = i / sr
  local env = math.exp(-t * 8)  -- envelope
  local noise = (love.math.random() * 2 - 1)  -- white noise
  local boom = math.sin(2 * math.pi * (80 - 60 * t) * t)  -- low frequency boom
  local sample = (noise * 0.6 + boom * 0.4) * env * 0.6
  sd:setSample(i, sample)
end
local ok, err = love.filesystem.write("assets/sounds/explosion.ogg", sd:getString())
if not ok then
  print("Error writing explosion.ogg:", err)
else
  print("explosion.ogg created successfully")
end