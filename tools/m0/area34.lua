local mem = manager.machine.devices[":maincpu"].spaces["program"]
local ports = manager.machine.ioport.ports
local F = function(p, n) return ports[p].fields[n] end
local coin, start = F(":COINS_DSW3", "Coin 1"), F(":COINS_DSW3", "1 Player Start")
local b1 = F(":P1_P2", "P1 Button 1")
local up, down, right, left = F(":P1_P2", "P1 Up"), F(":P1_P2", "P1 Down"), F(":P1_P2", "P1 Right"), F(":P1_P2", "P1 Left")
local pokes = {}
for a, v in string.gmatch(os.getenv("POKES") or "", "(%x+)=(%x+)") do pokes[#pokes+1] = {tonumber(a,16), tonumber(v,16)} end
local scr = manager.machine.screens[":screen"]
local out = io.open("log.txt", "w")
local fr, last = 0, -1
_G.f = emu.add_machine_frame_notifier(function()
  fr = fr + 1
  if mem:read_u8(0xE21D7) == 0 and fr < 2000 then mem:write_u8(0xE21D7, 2) end
  if fr > 1000 then for _, p in ipairs(pokes) do mem:write_u8(p[1], p[2]) end end
  local v = mem:read_u8(0xE21D7); if v ~= last then out:write(fr .. " S " .. v .. "\n"); out:flush(); last = v end
  coin:set_value((fr >= 600 and fr < 606) and 1 or 0)
  start:set_value((fr >= 620 and fr < 626) and 1 or 0)
  b1:set_value((fr % 8 < 4) and 1 or 0)
  local ph = (fr // 120) % 4
  up:set_value(ph == 0 and 1 or 0); down:set_value(ph == 2 and 1 or 0)
  right:set_value(((fr // 90) % 3 == 0) and 1 or 0); left:set_value(((fr // 90) % 3 == 1) and 1 or 0)
  if fr % 600 == 0 then
    local w, h = scr.width, scr.height; local px = scr:pixels()
    local o = io.open(string.format("f%06d.ppm", fr), "wb"); o:write(string.format("P6 %d %d 255\n", w, h))
    local t = {}
    for i = 0, w * h - 1 do local b, g, r = px:byte(i * 4 + 1, i * 4 + 3); t[#t+1] = string.char(r, g, b) end
    o:write(table.concat(t)); o:close()
  end
  if fr == tonumber(os.getenv("END")) then out:close(); manager.machine:exit() end
end)
