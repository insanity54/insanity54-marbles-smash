local json = require("lib.json")

local PlayerCache = {}
local PATH = "cache/players.json"

function PlayerCache.load()
  if not love.filesystem.getInfo(PATH) then return nil end
  local contents = love.filesystem.read(PATH)
  if not contents or contents == "" then return nil end
  local ok, data = pcall(json.decode, contents)
  if not ok or type(data) ~= "table" then return nil end
  return data.players or nil
end

function PlayerCache.save(players)
  love.filesystem.createDirectory("cache")
  local out = { savedAt = os.date("!%Y-%m-%dT%H:%M:%SZ"), players = {} }
  for _,p in ipairs(players or {}) do
    out.players[#out.players+1] = {
      youtube_id = p.youtube_id,
      username = p.username,
      avatar_url = p.avatar_url,
      comment_text = p.comment_text,
      source_url = p.source_url,
      avatar_cache = p.avatar_cache,
    }
  end
  local ok, encoded = pcall(json.encode, out)
  if not ok then return false, encoded end
  return love.filesystem.write(PATH, encoded)
end

return PlayerCache
