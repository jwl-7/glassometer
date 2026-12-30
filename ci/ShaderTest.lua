local Assert  = require('Assert')
local FakeCSP = require('FakeCSP')

---@class ShaderTest
local ShaderTest = {}

---A name on one side only is a compile error in game, which stops the app.
function ShaderTest.testShaderAndLuaHaveTheSameValues()
    FakeCSP.start(FakeCSP.car())
    local values = FakeCSP.run()
    local used = {}
    for name in FakeCSP.shader.shader:gmatch('%f[%w_]g%u%w*') do
        used[name] = true
        Assert.equal(values[name] ~= nil, true, name .. ' is set in Lua')
    end
    for name in pairs(values) do
        Assert.equal(used[name], true, name .. ' is used in the shader')
    end
end

function ShaderTest.testShaderAndLuaHaveTheSameRadius()
    FakeCSP.start(FakeCSP.car())
    FakeCSP.run()
    local radius = FakeCSP.shader.shader:match('DISC_RADIUS%s*=%s*([%d.]+)')
    Assert.equal(tonumber(radius), require('Glass').RADIUS, 'radius')
end

return ShaderTest
