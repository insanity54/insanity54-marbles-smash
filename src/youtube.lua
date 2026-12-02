local http = require("lib.http")
local json = require("lib.json")
local util = require("lib.util")

local Youtube = {}

local AVATAR_HOSTS = {
  ["yt3.googleusercontent.com"] = true,
  ["yt3.ggpht.com"] = true,
  ["ggpht.com"] = true,
  ["googleusercontent.com"] = true,
  ["ytimg.com"] = true,
}

local function hostAllowed(url)
  local host = url:match("^https://([^/]+)") or url:match("^http://([^/]+)")
  if not host then return false end
  host = host:lower()
  if AVATAR_HOSTS[host] then return true end
  for suffix,_ in pairs({[".googleusercontent.com"]=true,[".ggpht.com"]=true,[".ytimg.com"]=true}) do
    if host:sub(-#suffix) == suffix then return true end
  end
  return false
end

local function parseUrl(raw)
  local s = util.trim(raw)
  if s == "" then return nil end
  if not s:match("^https?://") then s = "https://" .. s:gsub("^/+", "") end
  return s
end

local function getHost(url)
  return (url:match("^https?://([^/]+)") or ""):lower():gsub("^www%.",""):gsub("^m%.","")
end

local function getPath(url)
  return url:match("^https?://[^/]+(/[^?#]*)") or "/"
end

local function getQueryParam(url, key)
  local q = url:match("%?([^#]+)")
  if not q then return nil end
  for pair in q:gmatch("[^&]+") do
    local k,v = pair:match("^([^=]+)=(.*)$")
    if k == key then
      v = v:gsub("+", " ")
      v = v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h,16)) end)
      return v
    end
  end
  return nil
end

function Youtube.extractChannelHandle(url)
  local path = getPath(url)
  local parts = {}
  for p in path:gmatch("[^/]+") do parts[#parts+1] = p end
  if parts[1] and parts[1]:sub(1,1) == "@" then
    return parts[1]:sub(2)
  end
  return nil
end

function Youtube.extractVideoId(url)
  local host = getHost(url)
  local path = getPath(url)
  if host == "youtu.be" then
    return path:match("^/([^/?#]+)")
  end
  if host == "youtube.com" or host == "music.youtube.com" or host == "youtube-nocookie.com" then
    local v = getQueryParam(url, "v")
    if v and v ~= "" then return v end
    local p1,p2 = path:match("^/([^/]+)/([^/?#]+)")
    if p1 == "shorts" or p1 == "embed" or p1 == "live" or p1 == "v" then return p2 end
  end
  return nil
end

function Youtube.cleanCommentText(raw)
  local s = tostring(raw or "")
  s = s:gsub("<[^>]*>", "")
  s = s:gsub("&nbsp;", " ")
  s = s:gsub("&amp;", "&")
  s = s:gsub("&lt;", "<")
  s = s:gsub("&gt;", ">")
  s = s:gsub("&quot;", '"')
  s = s:gsub("&#39;", "'")
  s = s:gsub("&#x27;", "'")
  s = s:gsub("%s+", " ")
  s = util.trim(s)
  if #s > 200 then s = s:sub(1, 200) end
  return s
end

local function runCmd(cmd)
  local h = io.popen(cmd, "r")
  if not h then return nil, "popen failed" end
  local out = h:read("*a")
  local ok = h:close()
  return out, ok
end

local function ytdlpJson(args)
  local cmd = { "yt-dlp", "--no-warnings", "-J" }
  for _,a in ipairs(args or {}) do cmd[#cmd+1] = a end
  local cmdStr = table.concat(cmd, " ")
  local out, ok = runCmd(cmdStr .. " 2>&1")
  if not out or out == "" then return nil, "yt-dlp produced no output" end
  -- find first JSON object in output (warnings may prefix)
  local idx = out:find("{")
  if not idx then
    return nil, "yt-dlp returned no JSON: " .. util.trim(out):sub(1, 300)
  end
  local okj, data = pcall(json.decode, out:sub(idx))
  if not okj then
    return nil, "yt-dlp JSON parse failed: " .. tostring(data) .. " | tail: " .. util.trim(out):sub(-200)
  end
  return data, nil
end

local function addPlayer(players, p)
  players[#players+1] = p
end

local function fetchCommentsWithYtdlp(url, maxResults)
  maxResults = maxResults or 100
  local data, err = ytdlpJson({
    "--skip-download",
    "--write-comments",
    "--extractor-args", "youtube:max_comments=" .. tostring(maxResults) .. ",all,0,0",
    util.shellQuote(url),
  })
  if not data then return nil, err end
  local comments = data.comments or {}
  local players = {}
  for _, c in ipairs(comments) do
    if type(c) == "table" then
      addPlayer(players, {
        youtube_id = c.author_id or "",
        username = c.author or "Unknown",
        avatar_url = c.author_thumbnail or "",
        comment_text = Youtube.cleanCommentText(c.text or ""),
        source_url = url,
      })
    end
  end
  return players, nil
end

local function fetchChannelWithYtdlp(url)
  -- Use flat playlist metadata to get channel info; this avoids downloading videos.
  local data, err = ytdlpJson({
    "--skip-download",
    "--flat-playlist",
    "--playlist-items", "1",
    util.shellQuote(url),
  })
  if not data then return nil, err end
  -- youtube:tab may return playlist with channel metadata
  local channelId = data.channel_id or data.uploader_id or data.id
  local title = data.channel or data.uploader or data.title
  local thumb = nil
  local thumbs = data.thumbnails or {}
  -- prefer avatar_uncropped or last
  for _,t in ipairs(thumbs) do
    if t.id == "avatar_uncropped" then thumb = t.url end
  end
  if not thumb and #thumbs > 0 then thumb = thumbs[#thumbs].url end
  if not title then return nil, "yt-dlp could not determine channel info" end
  return {
    youtube_id = channelId or "",
    username = title,
    avatar_url = thumb or "",
    comment_text = "",
    source_url = url,
  }, nil
end

function Youtube.fetchPlayers(urls, _apiKeyIgnored, opts)
  opts = opts or {}
  local maxResults = opts.maxCommentResults or 100
  local players = {}
  local errors = {}

  for _, raw in ipairs(urls or {}) do
    local url = parseUrl(raw)
    if url then
      local handle = Youtube.extractChannelHandle(url)
      local videoId = Youtube.extractVideoId(url)

      if videoId then
        local pls, err = fetchCommentsWithYtdlp(url, maxResults)
        if pls then
          for _,p in ipairs(pls) do addPlayer(players, p) end
          if #pls == 0 then
            errors[#errors+1] = "No comments found: " .. raw .. " (video may have comments disabled or none yet)"
          end
        else
          errors[#errors+1] = "Comment fetch failed: " .. raw .. " (" .. tostring(err) .. ")"
        end
      elseif handle then
        local p, err = fetchChannelWithYtdlp(url)
        if p then
          addPlayer(players, p)
        else
          errors[#errors+1] = "Channel lookup failed: " .. raw .. " (" .. tostring(err) .. ")"
        end
      else
        errors[#errors+1] = "Unrecognized URL: " .. raw
      end
    end
  end

  local seen = {}
  local unique = {}
  for _,p in ipairs(players) do
    local key = p.youtube_id and p.youtube_id ~= "" and ("id:"..p.youtube_id) or ("name:"..(p.username or ""))
    if not seen[key] then
      seen[key] = true
      unique[#unique+1] = p
    end
  end
  return unique, errors
end

function Youtube.ensureCacheDirs()
  love.filesystem.createDirectory("cache")
  love.filesystem.createDirectory("cache/avatars")
end

function Youtube.avatarCachePath(url)
  return "cache/avatars/" .. util.hash(url) .. ".img"
end

function Youtube.fetchAvatar(url)
  if not url or url == "" then return nil end
  if not hostAllowed(url) then return nil, "avatar host not allowed" end
  Youtube.ensureCacheDirs()
  local cachePath = Youtube.avatarCachePath(url)
  if love.filesystem.getInfo(cachePath) then
    return cachePath
  end
  local saveDir = love.filesystem.getSaveDirectory()
  local absPath = saveDir .. "/" .. cachePath
  local res, err = http.download(url, absPath, { timeout = 20 })
  if not res or not res.ok then
    return nil, err or ("status " .. tostring(res and res.status))
  end
  local ok, imgData = pcall(love.image.newImageData, cachePath)
  if not ok then
    love.filesystem.remove(cachePath)
    return nil, "invalid avatar image"
  end
  return cachePath, imgData
end

return Youtube
