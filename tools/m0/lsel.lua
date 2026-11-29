-- the menu's stage select from a reset: coin at C (6 frames), start at C+12 (6 frames), the stage cheat every frame
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local ports = manager.machine.ioport.ports
local coin = ports[":COINS_DSW3"].fields["Coin 1"]
local start = ports[":COINS_DSW3"].fields["1 Player Start"]
local C = tonumber(os.getenv("C")); local SA = tonumber(os.getenv("SA"), 16); local SV = tonumber(os.getenv("SV"))
local first = tonumber(os.getenv("SF") or "0")
local scr = manager.machine.screens[":screen"]
local fr, last = 0, -1
local shots = {}
for f in string.gmatch(os.getenv("SHOTS") or "", "%d+") do shots[tonumber(f)] = true end
local out = io.open(os.getenv("OUT") or "log.txt", "w")
_G.f = emu.add_machine_frame_notifier(function()
  fr = fr + 1
  if SV > 0 and mem:read_u8(SA) == first then mem:write_u8(SA, first + SV) end
  local v = mem:read_u8(SA); if v ~= last then out:write(string.format("%d S %02x\n", fr, v)); last = v end
  coin:set_value((fr >= C and fr < C + 6) and 1 or 0)
  local so = tonumber(os.getenv("SO") or "12"); local sh = tonumber(os.getenv("SH") or "6"); start:set_value((fr >= C + so and fr < C + so + sh) and 1 or 0)
  if shots[fr] then
    local w, h = scr.width, scr.height; local px = scr:pixels()
    local o = io.open(string.format("f%05d.ppm", fr), "wb"); o:write(string.format("P6 %d %d 255\n", w, h))
    local t = {}
    for i = 0, w * h - 1 do local b, g, r = px:byte(i * 4 + 1, i * 4 + 3); t[#t+1] = string.char(r, g, b) end
    o:write(table.concat(t)); o:close()
  end
  if fr == tonumber(os.getenv("END")) then out:close(); manager.machine:exit() end
end)
