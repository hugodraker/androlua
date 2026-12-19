-- ============================================================================
-- AndroLua Vector Physics & Particle Sandbox (Metatables & OOP Demo)
-- ============================================================================

if ACTIVITY == nil then
    toast("Open AndroLua to run the Vector Sandbox", true)
    return "No foreground Activity"
end

local AlertDialogBuilder  = luajava.bindClass("android.app.AlertDialog$Builder")
local LinearLayout        = luajava.bindClass("android.widget.LinearLayout")
local LayoutParams        = luajava.bindClass("android.widget.LinearLayout$LayoutParams")
local TextView            = luajava.bindClass("android.widget.TextView")
local Button              = luajava.bindClass("android.widget.Button")
local View                = luajava.bindClass("android.view.View")
local Color               = luajava.bindClass("android.graphics.Color")
local Paint               = luajava.bindClass("android.graphics.Paint")
local LinkedBlockingQueue = luajava.bindClass("java.util.concurrent.LinkedBlockingQueue")
local Thread              = luajava.bindClass("java.lang.Thread")

-- ============================================================================
-- 1. Vector2D Class using Lua Metatables (__add, __sub, __mul)
-- ============================================================================
local Vector2D = {}
Vector2D.__index = Vector2D

function Vector2D.new(x, y)
    local self = setmetatable({}, Vector2D)
    self.x = x or 0
    self.y = y or 0
    return self
end

function Vector2D.__add(a, b)
    return Vector2D.new(a.x + b.x, a.y + b.y)
end

function Vector2D.__sub(a, b)
    return Vector2D.new(a.x - b.x, a.y - b.y)
end

function Vector2D.__mul(a, scalar)
    return Vector2D.new(a.x * scalar, a.y * scalar)
end

-- ============================================================================
-- 2. Particle Class
-- ============================================================================
local Particle = {}
Particle.__index = Particle

function Particle.new(x, y, vx, vy, color)
    local self = setmetatable({}, Particle)
    self.pos = Vector2D.new(x, y)
    self.vel = Vector2D.new(vx, vy)
    self.acc = Vector2D.new(0, 0.5) -- Gravity
    self.color = color
    self.life = 100
    return self
end

function Particle:update(width, height)
    self.vel = self.vel + self.acc
    self.pos = self.pos + self.vel
    self.life = self.life - 2

    -- Bounce off screen walls
    if self.pos.x < 10 or self.pos.x > width - 10 then
        self.vel.x = self.vel.x * -0.8
    end
    if self.pos.y > height - 20 then
        self.pos.y = height - 20
        self.vel.y = self.vel.y * -0.7 -- Bounce with damping
    end
end

-- ============================================================================
-- 3. Custom Android View for Animation
-- ============================================================================
local particles = {}
local running = true

local SimView = luajava.createClass("android.view.View", {
    init = function(self, ctx)
        this.super(ctx)
        self:setBackgroundColor(Color.BLACK)
    end,
    onDraw = function(self, canvas)
        this.super(canvas)
        local w = self:getWidth()
        local h = self:getHeight()

        local paint = luajava.new(Paint)
        paint:setAntiAlias(true)

        -- Update and draw particles
        for i = #particles, 1, -1  do
            local p = particles[i]
            p:update(w, h)

            if p.life <= 0 then
                table.remove(particles, i)
            else
                paint:setColor(p.color)
                canvas:drawCircle(p.pos.x, p.pos.y, 16, paint)
            end
        end
    end
})

-- Animation Loop Thread
local animThread = luajava.new(Thread, luajava.createProxy("java.lang.Runnable", {
    run = function()
        while running do
            pcall(function()
                if ui.simView then
                    ui.simView:postInvalidate()
                end
            end)
            Thread.sleep(30)
        end
    end
}))

-- ============================================================================
-- UI Setup
-- ============================================================================
local eventQueue = luajava.new(LinkedBlockingQueue)
ui = {}

ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
    run = function()
        local root = luajava.new(LinearLayout, ACTIVITY)
        root:setOrientation(1)
        root:setPadding(16, 16, 16, 16)

        local lbl = luajava.new(TextView, ACTIVITY)
        lbl:setText("Tap 'Burst Particles' to spawn physics objects using Lua Metatable vectors:")
        root:addView(lbl, luajava.new(LayoutParams, -1, -2))

        ui.simView = luajava.new(SimView, ACTIVITY)
        root:addView(ui.simView, luajava.new(LayoutParams, -1, 800, 1.0))

        local btnBurst = luajava.new(Button, ACTIVITY)
        btnBurst:setText("Burst Particles")
        btnBurst:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v)
                local colors = { Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW, Color.CYAN, Color.MAGENTA }
                for i = 1, 15 do
                    local vx = math.random(-12, 12)
                    local vy = math.random(-22, -5)
                    local col = colors[math.random(1, #colors)]
                    table.insert(particles, Particle.new(300, 400, vx, vy, col))
                end
            end
        }))
        root:addView(btnBurst, luajava.new(LayoutParams, -1, -2))

        local btnClose = luajava.new(Button, ACTIVITY)
        btnClose:setText("Close")
        btnClose:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) ui.dlg:dismiss() end
        }))
        root:addView(btnClose, luajava.new(LayoutParams, -1, -2))

        ui.dlg = luajava.new(AlertDialogBuilder, ACTIVITY)
            :setTitle("Lua Metatable Vector Physics")
            :setView(root)
            :create()

        ui.dlg:setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
            onDismiss = function(d) 
                running = false
                eventQueue:offer("CLOSED") 
            end
        }))
        ui.dlg:show()
        animThread:start()
    end
}))

eventQueue:take()
return "Sandbox closed"