local _mfloor = math.floor
local _mmax   = math.max

local BLUR_KERNEL = 7 -- size of the blur in pixels of the small picture (7, 15, 23, 35, 63 or 127)
local BLUR_SCALE  = 2 -- the blurred picture is this many times smaller than the screen
local RADIUS      = 175 -- of the disc in dial units, the same as in the shader
local EXTENT      = 202 -- half size of the drawn square in dial units: the disc and its shadow

-- All lengths are in dial units: the disc has a radius of 175 at any scale.
-- Angles are in degrees, clockwise from the right.
local GLASS_SHADER = [[
    static const float DISC_RADIUS = 175.0;
    static const float SHADOW_SIZE = 22.0;
    static const float BEND        = 46.0;
    static const float BEND_WIDTH  = 42.0;
    static const float PILL_BEND   = 12.0;

    float3 iridescent(float t) {
        float3 cyan   = float3(0.2, 0.9, 1.0);
        float3 violet = float3(0.7, 0.3, 1.0);
        float3 gold   = float3(1.0, 0.75, 0.15);
        float cycle = frac(t) * 3.0;
        if (cycle < 1.0) return lerp(cyan, violet, cycle);
        if (cycle < 2.0) return lerp(violet, gold, cycle - 1.0);
        return lerp(gold, cyan, cycle - 2.0);
    }

    // how much of the pixel is inside, from the distance to the edge (negative inside)
    float coverage(float dist) {
        return saturate(0.5 - dist * gScale);
    }

    // degrees clockwise from a starting angle, 0 to 360
    float degreesFrom(float2 pos, float start) {
        return fmod(degrees(atan2(pos.y, pos.x)) - start + 720.0, 360.0);
    }

    // xy: direction to the nearest edge, z: distance to the edge of a rounded box
    float3 pillEdge(float2 pos, float2 center, float2 halfSize, float rounding) {
        float2 rel  = pos - center;
        float2 q    = abs(rel) - halfSize + rounding;
        float2 side = float2(rel.x < 0.0 ? -1.0 : 1.0, rel.y < 0.0 ? -1.0 : 1.0);
        float  dist = length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - rounding;
        float2 dir  = q.x > q.y ? float2(side.x, 0.0) : float2(0.0, side.y);
        if (q.x > 0.0 && q.y > 0.0) dir = side * q / max(length(q), 0.001);
        return float3(dir, dist);
    }

    float2 pillBend(float3 pill) {
        float edge = saturate(1.0 + pill.z / 9.0);
        return pill.xy * edge * edge * PILL_BEND * coverage(pill.z);
    }

    // light from the top left, a weaker reflection at the bottom right
    float lighting(float2 dir) {
        float facing = dot(dir, normalize(float2(-0.45, -0.9)));
        return 0.25 + 0.75 * (facing > 0.0 ? facing : -0.5 * facing);
    }

    float3 drawPill(float3 color, float3 pill, float4 tint, float4 border, float alpha) {
        float inside = coverage(pill.z) * alpha;
        float rim    = saturate(1.6 - abs(pill.z + 1.0) * 1.2);
        color = lerp(color, tint.rgb, tint.a * inside);
        color = lerp(color, border.rgb, rim * border.a * inside);
        return lerp(color, float3(1.0, 1.0, 1.0), rim * lighting(pill.xy) * 0.55 * inside);
    }

    float4 main(PS_IN pin) {
        float2 pos  = (pin.Tex - 0.5) * 2.0 * gExtent;
        float  r    = length(pos);
        float2 dir  = pos / max(r, 0.001);
        float  dist = r - DISC_RADIUS;

        // around the disc: a soft shadow, and the glow of the shift light over it
        float  shadow    = saturate(1.0 - (length(pos - float2(0.0, 5.0)) - DISC_RADIUS) / SHADOW_SIZE);
        float  glow      = saturate(1.0 - dist / SHADOW_SIZE);
        float  glowAlpha = glow * glow * gShift * 0.8;
        float  outAlpha  = max(shadow * shadow * 0.35, glowAlpha);
        float3 outColor  = gShiftColor.rgb * (glowAlpha / max(outAlpha, 0.001));

        float3 gearPill  = pillEdge(pos, float2(0.0, 44.0), float2(40.0, 26.0), 10.0);
        float3 speedPill = pillEdge(pos, float2(0.0, 103.0), float2(50.0, 25.0), 8.0);

        // the edge bends the picture like a lens, each color a little differently
        float  edge = saturate(1.0 + dist / BEND_WIDTH);
        float2 bend = (dir * edge * edge * BEND + pillBend(gearPill) + pillBend(speedPill)) * gScale;
        float3 color;
        color.r = txBlur.SampleLevel(samLinearClamp, (pin.PosH.xy - bend * 0.84) / gScreen, 0.0).r;
        color.g = txBlur.SampleLevel(samLinearClamp, (pin.PosH.xy - bend) / gScreen, 0.0).g;
        color.b = txBlur.SampleLevel(samLinearClamp, (pin.PosH.xy - bend * 1.16) / gScreen, 0.0).b;

        // covers more where the game is much brighter than the glass, so text stays readable in any light
        float3 weights = float3(0.3, 0.59, 0.11);
        float  gap     = saturate(abs(dot(color, weights) - dot(gTint.rgb, weights)));
        color = lerp(color, gTint.rgb, gTint.a + (1.0 - gTint.a) * 0.45 * gap);

        // iridescent band, highlight and sheen of the rim
        float turn  = degreesFrom(pos, 0.0) / 360.0;
        float light = lighting(dir);
        float band  = saturate(1.0 - abs(dist + 7.0) / 6.0);
        float rim   = saturate(1.8 - abs(dist + 1.2) * 1.1);
        float sheen = 0.30 * edge * edge * edge;
        color = lerp(color, iridescent(turn), band * 0.28);
        color = lerp(color, float3(1.0, 1.0, 1.0), saturate((rim * 0.95 + sheen) * light));
        color = lerp(color, gShiftColor.rgb, gShift * 0.85 * saturate(1.0 + dist / 14.0));

        // rpm: track, redline, filled part
        float rel     = degreesFrom(pos, 140.0);
        float t       = rel / 260.0;
        float unit    = radians(r); // length of one degree here
        float fadeIn  = saturate(t / 0.08);
        float ends    = fadeIn * saturate((1.0 - t) / 0.08);
        float ring    = abs(r - 152.0) - 7.0;
        float track   = coverage(ring);
        float outline = saturate(1.2 - abs(ring + 1.0));
        float onDial  = t < 1.0 ? 1.0 : 0.0;
        float redline = coverage((gRedline * 260.0 - rel) * unit) * onDial;
        float filled  = coverage((rel - gRpm * 260.0) * unit) * onDial * step(0.001, gRpm);
        color = lerp(color, float3(0.30, 0.35, 0.60), track * ends * 0.15);
        color = lerp(color, float3(1.0, 0.12, 0.12), track * redline * 0.45);
        color = lerp(color, iridescent(t), track * filled * fadeIn * 0.9);
        color = lerp(color, float3(1.0, 1.0, 1.0), track * outline * ends * 0.30);

        // boost: track, filled part, bright tip
        float boostRel  = degreesFrom(pos, 180.0);
        float boostT    = boostRel / 180.0;
        float boostRing = coverage(abs(r - 67.0) - 4.0) * (boostT < 1.0 ? 1.0 : 0.0) * gBoostAlpha;
        float boostEnd  = (boostRel - gBoost * 180.0) * unit;
        float heat      = saturate((gBoost - 0.75) / 0.25);
        float3 cold     = float3(0.0, lerp(0.55, 0.95, saturate(boostT / max(gBoost, 0.001))), 1.0);
        float3 boostCol = lerp(cold, float3(1.0, 0.75, 0.1), heat * saturate(boostT));
        float  hasBoost = step(0.001, gBoost);
        color = lerp(color, float3(0.15, 0.15, 0.30), boostRing * 0.4);
        color = lerp(color, boostCol, boostRing * coverage(boostEnd) * hasBoost * 0.88);
        color = lerp(color, float3(1.0, 1.0, 1.0), boostRing * coverage(abs(boostEnd) - 1.0) * hasBoost * 0.65);

        // raised glass: gear, speed and the lights
        color = drawPill(color, gearPill, gGearTint, gGearBorder, 1.0);
        color = drawPill(color, speedPill, float4(0.10, 0.10, 0.25, 0.35), float4(0.6, 0.45, 1.0, 0.4), 1.0);
        float2 lightSize = float2(18.0, 9.0);
        float3 absPill   = pillEdge(pos, float2(-22.0, -28.0), lightSize, 5.0);
        float3 tcPill    = pillEdge(pos, float2(22.0, -28.0), lightSize, 5.0);
        float3 brakePill = pillEdge(pos, float2(0.0, -48.0), lightSize, 5.0);
        color = drawPill(color, absPill, float4(0.75, 0.45, 0.0, 0.7), float4(1.0, 0.75, 0.1, 0.8), gLights.x);
        color = drawPill(color, tcPill, float4(0.0, 0.35, 0.75, 0.7), float4(0.3, 0.7, 1.0, 0.8), gLights.y);
        color = drawPill(color, brakePill, float4(0.7, 0.05, 0.05, 0.7), float4(1.0, 0.2, 0.2, 0.8), gLights.z);

        float  disc  = coverage(dist);
        float  alpha = lerp(outAlpha, 1.0, disc);
        float3 mixed = lerp(outColor * outAlpha, color, disc) / max(alpha, 0.001);
        return float4(mixed, alpha);
    }
]]

local _sim       = ac.getSim()
local _blur      = nil ---@type ui.ExtraCanvas?
local _blurSize  = vec2()
local _blurFrame = -1

---What the shader shows. All but the first three are set by the caller of `Glass.draw`.
---@class GlassValues
---@field gScreen vec2 @Size of the game window in pixels.
---@field gExtent number @Half size of the drawn square in dial units.
---@field gScale number @Pixels per dial unit.
---@field gTint rgbm @Color of the glass, `mult` is how much it covers the game.
---@field gRpm number @Filled part of the dial, 0 to 1.
---@field gRedline number @Start of the redline on the dial, 0 to 1 (above 1: none).
---@field gBoost number @Filled part of the boost gauge, 0 to 1.
---@field gBoostAlpha number @Visibility of the boost gauge, 0 to 1.
---@field gShift number @Strength of the shift light, 0 to 1.
---@field gShiftColor rgbm
---@field gGearTint rgbm
---@field gGearBorder rgbm
---@field gLights vec3 @ABS, TC and handbrake, 0 to 1 each.

local _shaderParams = {
    async     = true,
    p1        = vec2(),
    p2        = vec2(),
    blendMode = render.BlendMode.AlphaBlend,
    textures  = { txBlur = false },
    ---@type GlassValues
    values = {
        gScreen     = vec2(),
        gExtent     = EXTENT,
        gScale      = 1,
        gTint       = rgbm(0.05, 0.06, 0.12, 0.3),
        gRpm        = 0,
        gRedline    = 2,
        gBoost      = 0,
        gBoostAlpha = 0,
        gShift      = 0,
        gShiftColor = rgbm(1, 0.15, 0.08, 1),
        gGearTint   = rgbm(),
        gGearBorder = rgbm(),
        gLights     = vec3()
    },
    shader = GLASS_SHADER
}

---Blurs the picture of the game, once per frame.
local function updateBlur()
    if _blurFrame == _sim.frame then return end
    _blurFrame = _sim.frame

    local width  = _mmax(1, _mfloor(_sim.windowWidth / BLUR_SCALE))
    local height = _mmax(1, _mfloor(_sim.windowHeight / BLUR_SCALE))
    if not _blur or _blurSize.x ~= width or _blurSize.y ~= height then
        if _blur then _blur:dispose() end
        _blurSize:set(width, height)
        _blur = ui.ExtraCanvas(_blurSize)
        _shaderParams.textures.txBlur = _blur
    end
    _blur:gaussianBlurFrom('dynamic::screen', BLUR_KERNEL)
end

---@class Glass
local Glass = {
    RADIUS = RADIUS,
    values = _shaderParams.values
}

---Draws the glass disc with everything on it but the text, ticks and needle.
---@param cx number
---@param cy number
---@param scale number # Pixels per dial unit
---@return boolean # False if nothing was drawn (the shader is not ready yet)
function Glass.draw(cx, cy, scale)
    updateBlur()
    local size   = EXTENT * scale
    local values = _shaderParams.values
    values.gScreen:set(_sim.windowWidth, _sim.windowHeight)
    values.gScale = scale
    _shaderParams.p1:set(cx - size, cy - size)
    _shaderParams.p2:set(cx + size, cy + size)
    return ui.renderShader(_shaderParams) ~= false
end

return Glass
