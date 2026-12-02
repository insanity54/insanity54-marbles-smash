local util = require("lib.util")

local Physics = {}

function Physics.applyMotion(marbles, motionField, W, H, cfg, dt)
  if not motionField or not motionField.curr then return end
  local scale = cfg.motionForceScale or 120
  local threshold = cfg.motionDamageThreshold or 35
  local dmgMul = cfg.damageMultiplier or 1
  local attackForceScale = cfg.attackForceScale or 3.0

  for _,m in ipairs(marbles) do
    if m.alive then
      local mvx, mvy = motionField:sample(m.x, m.y, W, H)
      -- convert motion grid velocity into screen-space force
      local fx = mvx * scale
      local fy = mvy * scale
      local mag = util.len(fx, fy)
      local vuln = m:vulnerability(cfg)
      fx, fy = fx * vuln, fy * vuln

      m.vx = m.vx + fx * dt
      m.vy = m.vy + fy * dt
      m.lastMotionForce = mag
      m.motionAccelX = fx
      m.motionAccelY = fy

      -- damage from motion-induced force
      if mag > cfg.motionDamageThreshold then
        local excess = mag - cfg.motionDamageThreshold
        local dmg = excess * 0.02 * dt * dmgMul * vuln
        m.damage = m.damage + dmg
      end

      -- attack collision rects: temporary hitboxes from pronounced video motion
      if motionField.attacks then
        for _,a in ipairs(motionField.attacks) do
          if a.expires and a.expires > love.timer.getTime() then
            local ax = (a.x / motionField.w) * W
            local ay = (a.y / motionField.h) * H
            local ar = a.r / motionField.w * W
            local dx, dy = m.x - ax, m.y - ay
            local dist = math.sqrt(dx*dx + dy*dy)
            local maxDist = ar + m.radius
            if dist < maxDist then
              local dmg = (a.mag or 20) * 1.0 * dmgMul * vuln
              m.damage = m.damage + dmg
              local nx, ny = dx / (dist or 1), dy / (dist or 1)
              local impulse = attackForceScale * (a.mag or 20) * 0.4
              m.vx = m.vx + nx * impulse
              m.vy = m.vy + ny * impulse
              m.attackAccelX = nx * impulse
              m.attackAccelY = ny * impulse
            end
          end
        end
      end
    end
  end
end

function Physics.collideMarbles(marbles, cfg)
  local restitution = 0.92
  local dmgMul = cfg.damageMultiplier or 1
  for i=1,#marbles do
    local a = marbles[i]
    if a.alive then
      for j=i+1,#marbles do
        local b = marbles[j]
        if b.alive then
          local dx,dy = b.x-a.x, b.y-a.y
          local dist2 = dx*dx+dy*dy
          local minDist = a.radius + b.radius
          if dist2 < minDist*minDist and dist2 > 1e-8 then
            local dist = math.sqrt(dist2)
            local nx,ny = dx/dist, dy/dist
            local overlap = minDist - dist
            -- separate
            local totalMass = a.mass + b.mass
            a.x = a.x - nx * overlap * (b.mass/totalMass)
            a.y = a.y - ny * overlap * (b.mass/totalMass)
            b.x = b.x + nx * overlap * (a.mass/totalMass)
            b.y = b.y + ny * overlap * (a.mass/totalMass)
            -- relative velocity along normal
            local rvx, rvy = b.vx-a.vx, b.vy-a.vy
            local velN = rvx*nx + rvy*ny
            if velN < 0 then
              local impulse = -(1+restitution) * velN / (1/a.mass + 1/b.mass)
              local ix,iy = impulse*nx, impulse*ny
              a.vx = a.vx - ix/a.mass
              a.vy = a.vy - iy/a.mass
              b.vx = b.vx + ix/b.mass
              b.vy = b.vy + iy/b.mass
              -- small collision damage scaled by impact and vulnerability
              local impact = math.abs(velN)
              if impact > 60 then
                local dmg = (impact-60) * 0.002 * dmgMul
                a.damage = a.damage + dmg * a:vulnerability(cfg)
                b.damage = b.damage + dmg * b:vulnerability(cfg)
              end
            end
          end
        end
      end
    end
  end
end

function Physics.integrate(marbles, cfg, dt, W, H)
  local damping = 0.995
  local centerX, centerY = W / 2, H / 2
  local gforce = cfg.gravityWellForce
  local minDist = 1.0  -- avoid division by zero
  for _,m in ipairs(marbles) do
    if m.alive then
      -- gravity well toward screen center (always active, tapers with distance)
      local dx, dy = centerX - m.x, centerY - m.y
      local d = math.sqrt(dx*dx + dy*dy)
      if d > minDist then
        -- inverse distance falloff (1/d) - force tapers but never zero
        local strength = gforce / (d * 0.02 + 1)  -- soft falloff
        local nx, ny = dx / d, dy / d
        m.vx = m.vx + nx * strength * dt
        m.vy = m.vy + ny * strength * dt
      end
      m.vx = m.vx * damping
      m.vy = m.vy * damping
      local speed = util.len(m.vx,m.vy)
      local maxSpeed = 420
      if speed > maxSpeed then
        m.vx = m.vx / speed * maxSpeed
        m.vy = m.vy / speed * maxSpeed
      end
      m.x = m.x + m.vx * dt
      m.y = m.y + m.vy * dt
    end
  end
end

function Physics.checkBounds(marbles, W, H)
  local eliminated = {}
  for _,m in ipairs(marbles) do
    if m.alive then
      local out = nil
      if m.x + m.radius < 0 then out = "left"
      elseif m.x - m.radius > W then out = "right"
      elseif m.y + m.radius < 0 then out = "top"
      elseif m.y - m.radius > H then out = "bottom" end
      if out then
        m.alive = false
        m.eliminatedAt = love.timer.getTime()
        -- clamp explosion position to edge
        local ex,ey = m.x,m.y
        if out=="left" then ex=0 end
        if out=="right" then ex=W end
        if out=="top" then ey=0 end
        if out=="bottom" then ey=H end
        eliminated[#eliminated+1] = { marble=m, edge=out, x=ex, y=ey }
      end
    end
  end
  return eliminated
end

return Physics