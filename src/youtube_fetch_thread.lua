local args = ...
require("love.filesystem")
require("love.image")

love.filesystem.setIdentity(args.identity or "insanity54-marbles-smash")

-- set package path to include project root
local root = args.saveDir and (love.filesystem.getSource() or "") or ""
-- In love thread, getSource gives game source dir
local src = love.filesystem.getSource()
if src then
  package.path = src .. "/?.lua;" .. src .. "/?/init.lua;" .. package.path
end

local json = require("lib.json")
local Youtube = require("src.youtube")

local ok, players, errors = pcall(function()
  return Youtube.fetchPlayers(args.urls, nil, { maxCommentResults = 100 })
end)

if not ok then
  love.thread.getChannel("yt_fetch_result"):push(json.encode({ players={}, errors={tostring(players)} }))
  return
end

for _,p in ipairs(players or {}) do
  if p.avatar_url and p.avatar_url ~= "" then
    local path = Youtube.fetchAvatar(p.avatar_url)
    p.avatar_cache = path
  end
end

love.thread.getChannel("yt_fetch_result"):push(json.encode({ players = players or {}, errors = errors or {} }))
