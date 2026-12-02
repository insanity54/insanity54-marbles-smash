# AGENTS.md

## Repository state
- New/empty LÖVE2D project: no git repo, no Lua source, no build/test config yet. Current files are only media assets (`death.mp3`, `Super Smash Bros. 64 • All Sounds @SoundMeFreely [T0FDHubfHnA].mkv`).
- Do not create or modify `README.md` unless explicitly requested.

## Intended stack / constraints
- Game target: **Lua + LÖVE 11.x** (`love .` to run once scaffolded). Do not introduce a non-Lua game runtime.
- Video input: playlist/stream URL (m3u8/HLS, RTMP, or other FFmpeg-readable URL) decoded via **FFmpeg** subprocess; LÖVE has no native stream decode. Keep FFmpeg/thread cleanup on quit.
- YouTube/player fetching: use **`yt-dlp`** (installed on PATH) from Lua, not the YouTube Data API. Parse YouTube video/channel/handle/shorts URLs; for videos, run `yt-dlp -J --skip-download --write-comments --extractor-args "youtube:max_comments=... ,all,0,0"` and map `comments[].author/author_id/author_thumbnail/text` to players. For channel handles, use `yt-dlp -J --flat-playlist --playlist-items 0` for channel metadata. Clean comment text, dedupe by `youtube_id` then username, cache avatars in LÖVE save dir with host allowlist.
- Secrets/config: store settings in LÖVE save dir (`love.filesystem` identity), not in repo. No YouTube API key required.

## Planned game flow
- Screens: `title -> settings -> pre-game -> game -> endgame/leaderboard`.
- Core mechanics: optical-flow motion field from video pushes marbles; motion above threshold and orbiter contact deal damage scaled by damage multiplier; higher damage increases vulnerability to motion/orbiter. Marbles collide/bounce; only screen-exit eliminates with edge-stretched blurred explosion + sound. Last marble remaining wins; leaderboard by survival time.

## Local references
- Reference implementation for YouTube/player fetch patterns: `~/Documents/insanity54-marbles3d` (`server.ts`, `public/players.html`, `db.ts`). It is Bun/TS - port logic, not runtime.
- Environment check (verified): `love` 11.5, `ffmpeg`, `curl`, `luajit` are installed on PATH on this machine. No system LuaSocket/lua-https/OpenCV Lua bindings were found.
