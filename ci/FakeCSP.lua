-- Minimal stand-ins for the parts of CSP the app uses, so it runs outside the game.
-- Nothing is drawn: the texts and shader values of the last frame are kept for the tests.

---@class FakeCSP
---@field sim table
---@field cars table<integer, table>
---@field settings table @What the app has in `ac.storage`.
---@field texts table<string, boolean> @Texts drawn in the last frame.
---@field shader table @Parameters of the last `ui.renderShader` call.
---@field shaderReady boolean
---@field fallbackDrawn boolean @True if a circle as big as the disc was drawn.
local FakeCSP = {}

local vector = {}
vector.__index = vector

---@param x number|table
---@param y number?
---@param z number?
---@return table
function vector:set(x, y, z)
    if type(x) == 'table' then
        for k, v in pairs(x) do self[k] = v end
        if y then self.mult = y end
    else
        self.x, self.y, self.z = x, y, z
    end
    return self
end

---@return table
function vector:clone() return setmetatable({}, vector):set(self) end

---@param s number
---@return table
function vector:scale(s) return self:set(self.x * s, self.y * s) end

function vec2(x, y) return setmetatable({ x = x or 0, y = y or 0 }, vector) end
function vec3(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, vector) end

local WHITE = { r = 1, g = 1, b = 1 }
rgb  = { colors = { white = WHITE } }
rgbm = setmetatable({ colors = { white = WHITE } }, {
    __call = function(_, r, g, b, mult)
        return setmetatable({ r = r or 0, g = g or 0, b = b or 0, mult = mult or 1 }, vector)
    end
})

function refnumber(value)
    return { value = value, set = function(self, v) self.value = v end }
end

function math.lerp(a, b, t) return a + (b - a) * t end
function math.applyLag(value, target, lag, dt)
    return value + (target - value) * math.min(1, (1 - lag) * dt * 60)
end

-- any key gives a value, or a function that does nothing
local anyValue    = setmetatable({}, { __index = function() return 0 end })
local anyFunction = { __index = function() return function() end end }

render = { BlendMode = anyValue }

ac = {
    INIFormat       = anyValue,
    INIConfig       = { load = function() return { get = function(_, _, _, default) return default end } end },
    accessAppWindow = function() end,
    getSim          = function() return FakeCSP.sim end,
    getCar          = function(index) return FakeCSP.cars[index] end,
    storage         = function(layout)
        FakeCSP.settings = layout
        return layout
    end
}

ui = setmetatable({
    Alignment         = anyValue,
    StyleColor        = anyValue,
    MouseButton       = anyValue,
    windowSize        = function() return vec2(300, 300) end,
    ExtraCanvas       = function() return setmetatable({}, anyFunction) end,
    dwriteTextAligned = function(text) FakeCSP.texts[text] = true end,
    drawCircleFilled  = function(_, radius) if radius > 100 then FakeCSP.fallbackDrawn = true end end,
    renderShader      = function(params)
        FakeCSP.shader = params
        return FakeCSP.shaderReady
    end
}, anyFunction)

---@param values table? # Fields that differ from an idling road car
---@return table
function FakeCSP.car(values)
    local car = {
        rpm = 900, rpmLimiter = 7600, turboBoost = 0, gear = 1, speedKmh = 0, handbrake = 0,
        physicsAvailable = true, absInAction = false, tractionControlInAction = false
    }
    for k, v in pairs(values or {}) do car[k] = v end
    return car
end

---Starts the app anew with the given cars, the first one is watched.
---@param ... table
function FakeCSP.start(...)
    FakeCSP.sim         = { focusedCar = 0, frame = 0, windowWidth = 1920, windowHeight = 1080 }
    FakeCSP.cars        = {}
    FakeCSP.shaderReady = true
    for i, car in ipairs({ ... }) do FakeCSP.cars[i - 1] = car end
    script = {}
    package.loaded.Glass = nil
    dofile('Glassometer.lua')
end

---Runs the app for a second.
---@return table # Shader values of the last frame
function FakeCSP.run()
    for _ = 1, 60 do
        FakeCSP.sim.frame     = FakeCSP.sim.frame + 1
        FakeCSP.texts         = {}
        FakeCSP.fallbackDrawn = false
        script.glass(1 / 60)
    end
    return FakeCSP.shader.values
end

return FakeCSP
