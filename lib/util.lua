local util = {}

function util.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function util.lerp(a, b, t)
  return a + (b - a) * t
end

function util.len(x, y)
  return math.sqrt(x * x + y * y)
end

function util.norm(x, y)
  local l = math.sqrt(x * x + y * y)
  if l < 1e-8 then return 0, 0, 0 end
  return x / l, y / l, l
end

function util.dist(ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  return math.sqrt(dx * dx + dy * dy)
end

function util.sign(x)
  if x < 0 then return -1 end
  if x > 0 then return 1 end
  return 0
end

function util.shuffle(t)
  for i = #t, 2, -1 do
    local j = love.math.random(i)
    t[i], t[j] = t[j], t[i]
  end
  return t
end

function util.trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function util.splitLines(s)
  local out = {}
  for line in tostring(s or ""):gmatch("[^\r\n]+") do
    out[#out+1] = line
  end
  return out
end

function util.copy(t)
  if type(t) ~= "table" then return t end
  local r = {}
  for k,v in pairs(t) do r[k] = util.copy(v) end
  return r
end

function util.formatTime(sec)
  sec = math.max(0, sec or 0)
  local m = math.floor(sec / 60)
  local s = sec - m * 60
  return string.format("%d:%05.2f", m, s)
end

function util.hash(str)
  -- djb2
  local h = 5381
  for i=1,#str do
    h = (h * 33 + string.byte(str,i)) % 4294967296
  end
  return string.format("%08x", h)
end

function util.safeFilename(s)
  return tostring(s or ""):gsub("[^%w%._%-]", "_")
end

function util.shellQuote(s)
  s = tostring(s or "")
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

return util
