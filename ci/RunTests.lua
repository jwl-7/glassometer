-- Runs the tests outside the game: luajit ci/RunTests.lua (from the folder of the app).

local TESTS = {
    'GaugeTest',
    'ShaderTest'
}

package.path = arg[0]:gsub('[^/\\]+$', '') .. '?.lua;./?.lua;' .. package.path

local passed = 0
local failed = 0

for _, name in ipairs(TESTS) do
    local suite = require(name)
    local keys = {}
    for key in pairs(suite) do keys[#keys + 1] = key end
    table.sort(keys)

    for _, key in ipairs(keys) do
        local ok, err = pcall(suite[key])
        if ok then
            passed = passed + 1
            print(string.format('ok    %s.%s', name, key))
        else
            failed = failed + 1
            print(string.format('FAIL  %s.%s: %s', name, key, tostring(err)))
        end
    end
end

print(string.format('\n%d passed, %d failed', passed, failed))
os.exit(failed > 0 and 1 or 0)
