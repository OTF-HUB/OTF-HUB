local BASE = "https://raw.githubusercontent.com/OTF-HUB/OTF-HUB/main/src/"
local MODULES = {
	"core.lua",
	"farm.lua",
	"tele.lua",
	"race.lua",
	"cyborg.lua",
	"raid.lua",
	"esp_pvp.lua",
	"event.lua",
}

local ctx = {}
for _, name in ipairs(MODULES) do
	local url = BASE .. name .. "?t=" .. tostring(os.clock())
	local okSrc, src = pcall(function() return game:HttpGet(url) end)
	if not okSrc or type(src) ~= "string" or #src == 0 then
		warn("[OTF][Loader] Lỗi tải " .. name .. ": " .. tostring(src))
		return
	end
	local fn, err = loadstring(src, "@" .. name)
	if not fn then
		warn("[OTF][Loader] Lỗi cú pháp " .. name .. ": " .. tostring(err))
		return
	end
	local okRun, mod = pcall(fn)
	if not okRun or type(mod) ~= "function" then
		warn("[OTF][Loader] Lỗi return " .. name .. ": " .. tostring(mod))
		return
	end
	local okInit, initErr = pcall(mod, ctx)
	if not okInit then
		warn("[OTF][Loader] Lỗi chạy " .. name .. ": " .. tostring(initErr))
		return
	end
end

if ctx.boot then
	ctx.boot()
end
