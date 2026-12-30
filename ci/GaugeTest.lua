local Assert  = require('Assert')
local FakeCSP = require('FakeCSP')

---@class GaugeTest
local GaugeTest = {}

function GaugeTest.testRpmIsAccurate()
    FakeCSP.start(FakeCSP.car({ rpm = 6000 }))
    Assert.near(FakeCSP.run().gRpm * 8000, 6000, 1, 'rpm on the dial')
end

function GaugeTest.testDialFitsTheLimiter()
    FakeCSP.start(FakeCSP.car({ rpmLimiter = 7600 }))
    local values = FakeCSP.run()
    Assert.equal(FakeCSP.texts['8'], true, 'label 8')
    Assert.equal(FakeCSP.texts['9'], nil, 'label 9')
    Assert.near(values.gRedline * 8000, 7600 * 0.93, 1, 'redline')
end

function GaugeTest.testLongDialSkipsOddLabels()
    FakeCSP.start(FakeCSP.car({ rpmLimiter = 18000 }))
    FakeCSP.run()
    Assert.equal(FakeCSP.texts['20'], true, 'label 20')
    Assert.equal(FakeCSP.texts['19'], nil, 'label 19')
end

function GaugeTest.testUnknownLimiter()
    FakeCSP.start(FakeCSP.car({ rpmLimiter = 0, rpm = 13500 }))
    local values = FakeCSP.run()
    Assert.near(values.gRpm * 14000, 13500, 1, 'rpm on the grown dial')
    Assert.equal(values.gRedline > 1, true, 'no redline')
    Assert.equal(values.gShift, 0, 'no shift light')
end

function GaugeTest.testShiftLight()
    local car = FakeCSP.car({ rpm = 5000, gear = 3 })
    FakeCSP.start(car)
    Assert.equal(FakeCSP.run().gShift, 0, 'low rpm')
    car.rpm = 7100
    Assert.equal(FakeCSP.run().gShift > 0, true, 'near the limiter')
    car.gear = 0
    Assert.equal(FakeCSP.run().gShift, 0, 'in neutral')
    car.gear = 3
    FakeCSP.settings.shiftLight = false
    Assert.equal(FakeCSP.run().gShift, 0, 'turned off')
end

function GaugeTest.testBoost()
    local car = FakeCSP.car()
    FakeCSP.start(car)
    Assert.equal(FakeCSP.run().gBoostAlpha, 0, 'hidden without boost')
    car.turboBoost = 1.2
    local values = FakeCSP.run()
    Assert.equal(values.gBoostAlpha, 1, 'shown with boost')
    Assert.near(values.gBoost, 1, 1e-6, 'full at the peak')
    car.turboBoost = 0.6
    Assert.near(FakeCSP.run().gBoost, 0.5, 1e-6, 'half of the peak')
end

function GaugeTest.testLights()
    local car = FakeCSP.car({ absInAction = true, tractionControlInAction = true, handbrake = 1 })
    FakeCSP.start(car)
    local lights = FakeCSP.run().gLights
    Assert.equal(lights.x + lights.y + lights.z, 3, 'all on')
    car.physicsAvailable = false
    lights = FakeCSP.run().gLights
    Assert.equal(lights.x + lights.y, 0, 'no ABS and TC without physics')
    Assert.equal(lights.z, 1, 'handbrake without physics')
end

function GaugeTest.testFollowsTheWatchedCar()
    FakeCSP.start(FakeCSP.car({ turboBoost = 1 }), FakeCSP.car({ gear = -1 }))
    FakeCSP.run()
    FakeCSP.sim.focusedCar = 1
    Assert.equal(FakeCSP.run().gBoostAlpha, 0, 'boost starts over')
    Assert.equal(FakeCSP.texts['R'], true, 'gear of the other car')
    FakeCSP.sim.focusedCar = -1
    FakeCSP.run()
    Assert.equal(FakeCSP.texts['1'], true, 'own car when none is watched')
    Assert.equal(FakeCSP.texts['R'], nil, 'not the other car')
end

function GaugeTest.testSpeedUnits()
    FakeCSP.start(FakeCSP.car({ speedKmh = 100.5 }))
    FakeCSP.run()
    Assert.equal(FakeCSP.texts['62'] and FakeCSP.texts['MPH'], true, 'mph')
    FakeCSP.settings.imperial = false
    FakeCSP.run()
    Assert.equal(FakeCSP.texts['100'] and FakeCSP.texts['KMH'], true, 'km/h')
end

function GaugeTest.testPlainDiscUntilTheShaderIsReady()
    FakeCSP.start(FakeCSP.car())
    FakeCSP.run()
    Assert.equal(FakeCSP.fallbackDrawn, false, 'shader ready')
    FakeCSP.shaderReady = false
    FakeCSP.run()
    Assert.equal(FakeCSP.fallbackDrawn, true, 'shader not ready')
end

function GaugeTest.testSettingsWindow()
    FakeCSP.start(FakeCSP.car())
    script.settings()
end

return GaugeTest
