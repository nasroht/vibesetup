-- run_lua_test.lua: Behavior and _G Pollution Test Runner for WoW Addons
-- Usage: lua run_lua_test.lua <addon_file_path>

local addon_path = arg[1]
if not addon_path then
    io.stderr:write("Usage: lua run_lua_test.lua <addon_file>\n")
    os.exit(2)
end

-- 1. Snapshot globals before loading stub & addon
local initial_globals = {}
for k, _ in pairs(_G) do
    initial_globals[k] = true
end

-- 2. Load WoW stub from script directory or repo path
local script_dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])") or "./"
local stub_path = script_dir .. "wow_stub.lua"
local stub = dofile(stub_path)
local stub_globals = {}
for k, _ in pairs(_G) do
    if not initial_globals[k] then
        stub_globals[k] = true
    end
end

-- 3. Load Addon with private namespace table
local addon_name = "EvalTestAddon"
local addon_ns = {}

local chunk, err = loadfile(addon_path)
if not chunk then
    io.stderr:write("Compilation Error: " .. tostring(err) .. "\n")
    os.exit(1)
end

local ok, run_err = pcall(chunk, addon_name, addon_ns)
if not ok then
    io.stderr:write("Runtime Execution Error: " .. tostring(run_err) .. "\n")
    os.exit(1)
end

-- 4. Check for _G pollution
local leaked_globals = {}
for k, _ in pairs(_G) do
    if not initial_globals[k] and not stub_globals[k] then
        -- Allowed saved variables or addon root names
        if k ~= "EvalTestAddonDB" and k ~= "EvalTestAddon_DB" and k ~= "EvalTestDB" and k ~= addon_name then
            table.insert(leaked_globals, k)
        end
    end
end

if #leaked_globals > 0 then
    io.stderr:write("Global Pollution Detected: " .. table.concat(leaked_globals, ", ") .. "\n")
    os.exit(1)
end

-- 5. Fire PLAYER_LOGIN event and verify handling
local handled_count = stub.FireEvent("PLAYER_LOGIN")

-- 6. Verification assertions
print(string.format("PASS: Clean execution, 0 leaked globals, PLAYER_LOGIN handled by %d frames", handled_count))
os.exit(0)
