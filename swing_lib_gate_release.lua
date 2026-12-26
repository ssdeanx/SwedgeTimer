--=========================================================================================
-- Swing-library gate release (see swing_lib_gate.lua).
--
-- The vendored LibClassicSwingTimerAPI TOC line sits between the gate and this file. On
-- a gated client the library returned at its LibStub guard, so the stub the gate
-- registered is removed here: the shared LibStub registry must not keep a fake
-- LibClassicSwingTimerAPI for the rest of the session (another addon embedding the real
-- library would otherwise receive the stub instead of its own copy).
--
-- On a classic-line client the gate did nothing and the real library registered itself,
-- so there is nothing to release.
--=========================================================================================
local _ = ...

local MAJOR = "LibClassicSwingTimerAPI"

-- The registry tables are LibStub internals (not part of its documented API), so they
-- are reached with rawget/rawset instead of `LibStub.libs` field access: the write is
-- intentional (see the header) and raw access keeps it a deliberate registry
-- operation rather than an undefined-field read.
---@type table?
local libs = LibStub ~= nil and rawget(LibStub, "libs") or nil
if type(libs) == "table" then
    local lib = libs[MAJOR]
    if lib ~= nil and lib.__st_gate_stub == true then
        libs[MAJOR] = nil
        ---@type table?
        local minors = rawget(LibStub, "minors")
        if type(minors) == "table" then
            minors[MAJOR] = nil
        end
    end
end
