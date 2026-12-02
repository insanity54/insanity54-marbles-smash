local json = require("lib.json")

local http = {}

local function run(cmd)
  local h = io.popen(cmd, "r")
  if not h then return nil, "popen failed" end
  local out = h:read("*a")
  local ok, kind, code = h:close()
  if ok == true then return out, nil, 0 end
  -- Lua 5.1/LuaJIT: close returns true/nil; Lua 5.2+ returns ok,exit,code
  if type(ok) == "number" then
    -- some environments
    return out, nil, ok
  end
  return out, kind or "error", code or 1
end

local function shellQuote(s)
  s = tostring(s or "")
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

function http.request(opts)
  opts = opts or {}
  local url = assert(opts.url, "url required")
  local method = opts.method or "GET"
  local headers = opts.headers or {}
  local timeout = opts.timeout or 20
  local body = opts.body
  local outFile = opts.outputFile

  local cmd = {"curl", "-sS", "-L", "--max-time", tostring(timeout), "-X", method}
  for k,v in pairs(headers) do
    cmd[#cmd+1] = "-H"
    cmd[#cmd+1] = shellQuote(k .. ": " .. v)
  end
  if body ~= nil then
    cmd[#cmd+1] = "--data"
    cmd[#cmd+1] = shellQuote(body)
  end
  cmd[#cmd+1] = shellQuote(url)
  if outFile then
    cmd[#cmd+1] = "-o"
    cmd[#cmd+1] = shellQuote(outFile)
  end
  -- write http code to stdout end marker; easier to capture separately
  local marker = "__HTTP_CODE__:"
  cmd[#cmd+1] = "-w"
  cmd[#cmd+1] = shellQuote("\n" .. marker .. "%{http_code}")

  local cmdStr = table.concat(cmd, " ")
  local out, err, code = run(cmdStr)
  if not out then return nil, err or "curl failed" end

  local bodyPart, status = out:match("^(.*)\n" .. marker .. "(%d+)%s*$")
  if not status then
    bodyPart = out
    status = "0"
  end
  local statusNum = tonumber(status) or 0
  if err and statusNum == 0 then
    return nil, tostring(err), statusNum, bodyPart
  end
  return {
    status = statusNum,
    body = bodyPart,
    ok = statusNum >= 200 and statusNum < 300,
  }
end

function http.getJSON(url, opts)
  opts = opts or {}
  opts.url = url
  opts.method = opts.method or "GET"
  opts.headers = opts.headers or {}
  opts.headers["Accept"] = opts.headers["Accept"] or "application/json"
  local res, err, status, raw = http.request(opts)
  if not res then return nil, err, status, raw end
  local ok, data = pcall(json.decode, res.body)
  if ok then
    res.data = data
    return res, nil, res.status, res.body
  end
  -- keep body for error diagnostics
  return res, "json decode failed: " .. tostring(data), res.status, res.body
end

function http.download(url, outputFile, opts)
  opts = opts or {}
  opts.url = url
  opts.outputFile = outputFile
  opts.method = "GET"
  return http.request(opts)
end

return http
