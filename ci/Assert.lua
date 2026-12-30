---@class Assert
local Assert = {}

---@param actual any
---@param expected any
---@param label string
function Assert.equal(actual, expected, label)
    if actual ~= expected then
        error(string.format('%s: expected %s, got %s', label, tostring(expected), tostring(actual)), 2)
    end
end

---@param actual number
---@param expected number
---@param tolerance number
---@param label string
function Assert.near(actual, expected, tolerance, label)
    if math.abs(actual - expected) > tolerance then
        error(string.format('%s: expected %g, got %g', label, expected, actual), 2)
    end
end

return Assert
