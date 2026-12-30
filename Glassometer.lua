local Glass = require('Glass')

local COLOR_BLUE_CORNFLOWER = rgbm(0.40, 0.50, 0.80, 0.50)
local COLOR_BLUE_DEEP       = rgbm(0.04, 0.06, 0.12, 0.50)
local COLOR_BLUE_ICE        = rgbm(0.92, 0.92, 0.96, 1.00)
local COLOR_BLUE_INDIGO     = rgbm(0.04, 0.04, 0.14, 1.00)
local COLOR_BLUE_SKY_BRIGHT = rgbm(0.55, 0.70, 1.00, 1.00)
local COLOR_BLUE_SKY        = rgbm(0.31, 0.63, 1.00, 0.50)
local COLOR_FALLBACK        = rgbm(0.05, 0.06, 0.12, 0.70)
local COLOR_GREY            = rgbm(0.20, 0.20, 0.20, 1.00)
local COLOR_GOLD_BRIGHT     = rgbm(1.00, 0.85, 0.40, 1.00)
local COLOR_GOLD_SOFT       = rgbm(1.00, 0.85, 0.40, 0.75)
local COLOR_RED             = rgbm(1.00, 0.10, 0.10, 1.00)
local COLOR_RED_CRIMSON     = rgbm(0.12, 0.02, 0.02, 0.50)
local COLOR_RED_MAROON      = rgbm(0.70, 0.03, 0.03, 1.00)
local COLOR_RED_ORANGE      = rgbm(1.00, 0.20, 0.10, 1.00)
local COLOR_RED_SCARLET     = rgbm(1.00, 0.20, 0.20, 1.00)
local COLOR_RED_SOFT        = rgbm(1.00, 0.50, 0.45, 1.00)
local COLOR_RED_VIBRANT     = rgbm(1.00, 0.15, 0.15, 0.50)
local COLOR_VIOLET          = rgbm(0.59, 0.39, 1.00, 0.50)
local COLOR_VIOLET_SOFT     = rgbm(0.51, 0.39, 0.86, 1.00)
local COLOR_YELLOW_AMBER    = rgbm(1.00, 0.82, 0.15, 1.00)
local COLOR_YELLOW_BRONZE   = rgbm(0.08, 0.06, 0.02, 0.50)
local COLOR_YELLOW_GOLDEN   = rgbm(1.00, 0.75, 0.10, 0.50)
local COLOR_YELLOW_OFF      = rgbm(1.00, 0.86, 0.39, 1.00)

local FONT = 'Orbitron:orbitron.ttf'

local KMH_TO_MPH = 0.621371

-- the dial is laid out in units, `Glass.RADIUS` of them from its center to its edge
local TOTAL_SWEEP     = 260 -- degrees, the shader has the same two angles
local ARC_START       = 140
local PIXELS_PER_UNIT = 128 / Glass.RADIUS

local RPM_LAG        = 0.6
local DIAL_DEFAULT   = 8     -- thousands of rpm, for a car without a known limiter
local DIAL_MAX_STEP1 = 12    -- a longer dial has a label every 2000 rpm
local LIMITER_MAX    = 30000 -- a higher limiter means the car has none
local REDLINE_FROM   = 0.93  -- parts of the limiter, like the two below
local SHIFT_FROM     = 0.90
local SHIFT_FLASH    = 0.97
local FLASH_PERIOD   = 0.16  -- seconds
local BOOST_SHOWN    = 0.05  -- bar, the gauge appears once the car has made more
local BOOST_MIN_PEAK = 0.5
local HANDBRAKE_ON   = 0.05
local DEFAULT_TINT   = 0.3

local SETTINGS     = ac.storage({ scale = 1, imperial = true, tint = DEFAULT_TINT, shiftLight = true }, 'glass_')
local APP_MANIFEST = ac.INIConfig.load('manifest.ini', ac.INIFormat.Extended)
local APP_NAME     = APP_MANIFEST:get('ABOUT', 'NAME', '')
local WINDOW_ID    = APP_MANIFEST:get('WINDOW_0', 'ID', '')
local WINDOW_NAME  = 'IMGUI_LUA_' .. APP_NAME .. '_' .. WINDOW_ID
local WINDOW_SIZE  = vec2(300, 300)
local APP_WINDOW   = ac.accessAppWindow(WINDOW_NAME)

local _mceil  = math.ceil
local _mcos   = math.cos
local _mfloor = math.floor
local _mlerp  = math.lerp
local _mmax   = math.max
local _mmin   = math.min
local _mrad   = math.rad
local _msin   = math.sin

local _sim       = ac.getSim()
local _car       = nil ---@type ac.StateCar?
local _carIndex  = -1
local _rpm       = 0
local _dialMax   = DIAL_DEFAULT
local _boostPeak = 0
local _flashTime = 0
local _color     = rgbm()
local _scale     = refnumber(SETTINGS.scale)
local _tint      = refnumber(SETTINGS.tint * 100)

---@param gear integer
---@return string
local function getGearName(gear)
    if gear == -1 then return 'R'
    elseif gear == 0 then return 'N'
    else return tostring(gear) end
end

---@param gear string
---@return rgbm tint
---@return rgbm border
---@return rgbm text
local function getGearColors(gear)
    if gear == 'R' then return COLOR_RED_CRIMSON, COLOR_RED_VIBRANT, COLOR_RED_SCARLET
    elseif gear == 'N' then return COLOR_BLUE_DEEP, COLOR_BLUE_CORNFLOWER, COLOR_BLUE_SKY_BRIGHT
    else return COLOR_YELLOW_BRONZE, COLOR_YELLOW_GOLDEN, COLOR_YELLOW_AMBER end
end

---@param t number # Position in the cycle of colors, 0 to 1
---@param alpha number
---@return rgbm # Shared, only valid until the next use of `_color`
local function iridColor(t, alpha)
    local cycle = (t * 3) % 3
    local phase = cycle % 1
    local seg = _mfloor(cycle) % 3

    if seg == 0 then
        _color.r = _mlerp(0.2, 0.7, phase)
        _color.g = _mlerp(0.9, 0.3, phase)
        _color.b = 1.0
    elseif seg == 1 then
        _color.r = _mlerp(0.7, 1.0, phase)
        _color.g = _mlerp(0.3, 0.75, phase)
        _color.b = _mlerp(1.0, 0.15, phase)
    else
        _color.r = _mlerp(1.0, 0.2, phase)
        _color.g = _mlerp(0.75, 0.9, phase)
        _color.b = _mlerp(0.15, 1.0, phase)
    end

    _color.mult = alpha
    return _color
end

---Draws centered text around a point.
---@param text string
---@param x number
---@param y number
---@param fontSize number
---@param width number
---@param height number
---@param color rgbm
local function drawText(text, x, y, fontSize, width, height, color)
    ui.setCursor(vec2(x - width / 2, y - height / 2))
    ui.dwriteTextAligned(text, fontSize, ui.Alignment.Center, ui.Alignment.Center, vec2(width, height), false, color)
end

---@param cx number
---@param cy number
---@param scale number # Pixels per dial unit
---@param redline number # Position on the dial, 0 to 1 (above 1: none)
local function drawTicks(cx, cy, scale, redline)
    local step = _dialMax > DIAL_MAX_STEP1 and 2 or 1

    for i = 0, _dialMax, step do
        local t = i / _dialMax
        local a = _mrad(ARC_START + t * TOTAL_SWEEP)
        local x, y = _mcos(a), _msin(a)
        local isRed = t >= redline
        ui.drawLine(
            vec2(cx + x * 130 * scale, cy + y * 130 * scale),
            vec2(cx + x * 144 * scale, cy + y * 144 * scale),
            isRed and COLOR_RED_SCARLET or iridColor(t, 1), 4 * scale
        )

        _color:set(rgb.colors.white, 0.9)
        drawText(tostring(i), cx + x * 110 * scale, cy + y * 110 * scale, 16 * scale, 32 * scale, 22 * scale,
            isRed and COLOR_RED_SOFT or _color)
    end
end

---@param cx number
---@param cy number
---@param scale number # Pixels per dial unit
---@param angleDeg number
local function drawNeedle(cx, cy, scale, angleDeg)
    local a    = _mrad(angleDeg)
    local x, y = _mcos(a) * scale, _msin(a) * scale
    local center = vec2(cx, cy)
    local tip    = vec2(cx + x * 138, cy + y * 138)
    local base   = vec2(cx - x * 20, cy - y * 20)
    local left   = vec2(base.x - y * 5, base.y + x * 5)
    local right  = vec2(base.x + y * 5, base.y - x * 5)

    ui.beginGradientShade()
    ui.drawTriangleFilled(left, tip, right, COLOR_RED)
    ui.endGradientShade(tip, base, COLOR_RED_ORANGE, COLOR_RED_MAROON)
    ui.drawCircleFilled(center, 13 * scale, COLOR_BLUE_INDIGO, 24)
    ui.drawCircleFilled(center, 8 * scale, COLOR_BLUE_ICE, 20)
    _color:set(rgb.colors.white, 0.4)
    ui.drawCircle(center, 13 * scale, _color, 24, 1.5 * scale)
end

---@param cx number
---@param cy number
---@param scale number # Pixels per dial unit
---@param speedKmh number
local function drawSpeed(cx, cy, scale, speedKmh)
    local speed = _mfloor(SETTINGS.imperial and speedKmh * KMH_TO_MPH or speedKmh)
    drawText(tostring(speed), cx, cy + 101 * scale, 36 * scale, 120 * scale, 50 * scale,
        iridColor(_mmin(speedKmh / 320, 1), 0.95))
    _color:set(rgb.colors.white, 0.75)
    drawText(SETTINGS.imperial and 'MPH' or 'KMH', cx, cy + 141 * scale, 18 * scale, 100 * scale, 24 * scale, _color)
end

---@param cx number
---@param cy number
---@param scale number # Pixels per dial unit
---@param lights vec3 # ABS, TC and handbrake, shown above 0
local function drawLightLabels(cx, cy, scale, lights)
    local size, width, height = 12 * scale, 36 * scale, 18 * scale
    if lights.x > 0 then drawText('ABS', cx - 22 * scale, cy - 28 * scale, size, width, height, rgbm.colors.white) end
    if lights.y > 0 then drawText('TC', cx + 22 * scale, cy - 28 * scale, size, width, height, rgbm.colors.white) end
    if lights.z > 0 then drawText('HB', cx, cy - 48 * scale, size, width, height, rgbm.colors.white) end
end

---Takes the car that is being watched, and starts over when it is another one.
---@return ac.StateCar?
local function updateCar()
    local index = _mmax(_sim.focusedCar, 0)
    if index ~= _carIndex or not _car then
        _carIndex  = index
        _car       = ac.getCar(index)
        _rpm       = _car and _car.rpm or 0
        _dialMax   = DIAL_DEFAULT
        _boostPeak = 0
    end
    return _car
end

---Fits the dial to the car.
---@param limiter number # 0 if unknown: the dial then grows with the rpm
local function updateDialMax(limiter)
    local max = limiter > 0 and _mfloor(limiter / 1000) + 1
        or _mmax(_dialMax, _mceil(_rpm / 1000))
    if max > DIAL_MAX_STEP1 then max = max + max % 2 end
    _dialMax = max
end

---@param car ac.StateCar
---@param limiter number # 0 if unknown
---@param dt number
---@return number # Strength of the shift light, 0 to 1
local function updateShiftLight(car, limiter, dt)
    local part = limiter > 0 and car.rpm / limiter or 0
    if not SETTINGS.shiftLight or car.gear < 1 or part < SHIFT_FROM then
        _flashTime = 0
        return 0
    end
    if part < SHIFT_FLASH then
        _flashTime = 0
        return (part - SHIFT_FROM) / (SHIFT_FLASH - SHIFT_FROM) * 0.7
    end
    _flashTime = _flashTime + dt
    return _flashTime % FLASH_PERIOD < FLASH_PERIOD / 2 and 1 or 0.25
end

---@param scale number
local function setScale(scale)
    SETTINGS.scale = scale
    if APP_WINDOW then
        APP_WINDOW:resize(WINDOW_SIZE:clone():scale(SETTINGS.scale))
    end
end

---Pins or unpins the window with a right-click.
local function handleWindowPin()
    if APP_WINDOW and ui.windowHovered() and ui.mouseClicked(ui.MouseButton.Right) then
        APP_WINDOW:setPinned(not APP_WINDOW:pinned())
    end
end

---Settings window.
function script.settings()
    ui.pushDWriteFont(FONT)
    ui.pushStyleColor(ui.StyleColor.Button, COLOR_GREY)
    ui.pushStyleColor(ui.StyleColor.ButtonHovered, COLOR_BLUE_SKY)
    ui.pushStyleColor(ui.StyleColor.ButtonActive, COLOR_VIOLET_SOFT)
    ui.pushStyleColor(ui.StyleColor.SliderGrab, COLOR_GOLD_SOFT)
    ui.pushStyleColor(ui.StyleColor.SliderGrabActive, COLOR_GOLD_BRIGHT)
    ui.pushStyleColor(ui.StyleColor.FrameBg, COLOR_GREY)
    ui.pushStyleColor(ui.StyleColor.FrameBgHovered, COLOR_BLUE_SKY)
    ui.pushStyleColor(ui.StyleColor.FrameBgActive, COLOR_VIOLET)

    ui.text('['); ui.sameLine(0, 0)
    ui.textColored('RIGHT', COLOR_YELLOW_OFF); ui.sameLine(0, 0)
    ui.text('-'); ui.sameLine(0, 0)
    ui.textColored('CLICK', COLOR_YELLOW_OFF); ui.sameLine(0, 0)
    ui.text('] to '); ui.sameLine(0, 0)
    ui.textColored('pin ', COLOR_YELLOW_OFF); ui.sameLine(0, 0)
    ui.text('tachometer')

    local label = SETTINGS.imperial and 'Speed Units: MPH' or 'Speed Units: KMH'
    if ui.button(label .. '##units', vec2(156, 22)) then
        SETTINGS.imperial = not SETTINGS.imperial
    end

    ui.setNextItemWidth(156)
    if ui.slider('##scale', _scale, 0.1, 5, 'Scale: %.1f') then
        setScale(_scale.value)
    end
    if ui.itemClicked(ui.MouseButton.Right) then
        _scale:set(1)
        setScale(1)
    end

    ui.setNextItemWidth(156)
    if ui.slider('##tint', _tint, 0, 100, 'Glass tint: %.0f%%') then
        SETTINGS.tint = _tint.value / 100
    end
    if ui.itemClicked(ui.MouseButton.Right) then
        _tint:set(DEFAULT_TINT * 100)
        SETTINGS.tint = DEFAULT_TINT
    end

    if ui.checkbox('Shift light', SETTINGS.shiftLight) then
        SETTINGS.shiftLight = not SETTINGS.shiftLight
    end

    ui.popStyleColor(8)
    ui.popDWriteFont()
end

---Main window.
---@param dt number
function script.glass(dt)
    local car = updateCar()
    if not car then return end

    local size    = ui.windowSize()
    local cx, cy  = size.x / 2, size.y / 2
    local scale   = PIXELS_PER_UNIT * SETTINGS.scale
    local limiter = car.rpmLimiter < LIMITER_MAX and car.rpmLimiter or 0

    _rpm = math.applyLag(_rpm, car.rpm, RPM_LAG, dt)
    updateDialMax(limiter)
    _boostPeak = _mmax(_boostPeak, car.turboBoost)

    local rpmPart = _rpm / (_dialMax * 1000)
    local redline = limiter > 0 and limiter * REDLINE_FROM / (_dialMax * 1000) or 2
    local gear    = getGearName(car.gear)
    local gearTint, gearBorder, gearColor = getGearColors(gear)

    local values = Glass.values
    values.gTint.mult  = SETTINGS.tint
    values.gRpm        = _mmin(rpmPart, 1)
    values.gRedline    = redline
    values.gBoost      = _mmin(_mmax(car.turboBoost, 0) / _mmax(_boostPeak, BOOST_MIN_PEAK), 1)
    values.gBoostAlpha = _boostPeak > BOOST_SHOWN and 1 or 0
    values.gShift      = updateShiftLight(car, limiter, dt)
    values.gGearTint:set(gearTint)
    values.gGearBorder:set(gearBorder)
    values.gLights:set(
        car.physicsAvailable and car.absInAction and 1 or 0,
        car.physicsAvailable and car.tractionControlInAction and 1 or 0,
        car.handbrake > HANDBRAKE_ON and 1 or 0
    )

    if not Glass.draw(cx, cy, scale) then
        ui.drawCircleFilled(vec2(cx, cy), Glass.RADIUS * scale, COLOR_FALLBACK, 80)
    end

    ui.pushDWriteFont(FONT)
    drawTicks(cx, cy, scale, redline)
    drawText(gear, cx, cy + 42 * scale, 44 * scale, 80 * scale, 52 * scale, gearColor)
    drawSpeed(cx, cy, scale, car.speedKmh)
    drawLightLabels(cx, cy, scale, values.gLights)
    drawNeedle(cx, cy, scale, ARC_START + _mmin(rpmPart, 1.02) * TOTAL_SWEEP)
    ui.popDWriteFont()
    handleWindowPin()
end
