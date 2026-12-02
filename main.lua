local App = require("src.app")
local Title = require("src.ui.screens.title")
local Settings = require("src.ui.screens.settings")
local Pregame = require("src.ui.screens.pregame")
local Game = require("src.ui.screens.game")
local Endgame = require("src.ui.screens.endgame")

local app

function love.load()
  love.math.setRandomSeed(os.time())
  love.graphics.setBackgroundColor(0.07,0.07,0.09)
  app = App.new()
  app:load()

  local sm = app.screenManager
  sm:register("title", Title.new(app))
  sm:register("settings", Settings.new(app))
  sm:register("pregame", Pregame.new(app))
  sm:register("game", Game.new(app))
  sm:register("endgame", Endgame.new(app))

  sm:goto("title")
end

function love.update(dt)
  if app then app.screenManager:update(dt) end
end

function love.draw()
  if app then app.screenManager:draw() end
end

function love.mousepressed(x,y,button)
  if app then app.screenManager:mousepressed(x,y,button) end
end
function love.mousereleased(x,y,button)
  if app then app.screenManager:mousereleased(x,y,button) end
end
function love.mousemoved(x,y,dx,dy)
  if app then app.screenManager:mousemoved(x,y,dx,dy) end
end
function love.wheelmoved(dx,dy)
  if app then app.screenManager:wheelmoved(dx,dy) end
end
function love.keypressed(key,scancode,isrepeat)
  if app then app.screenManager:keypressed(key,scancode,isrepeat) end
end
function love.textinput(t)
  if app then app.screenManager:textinput(t) end
end

function love.quit()
  if app and app.screenManager and app.screenManager.current and app.screenManager.current.leave then
    app.screenManager.current:leave()
  end
end
