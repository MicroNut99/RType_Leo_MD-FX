-- play.lua, and the main CPU's RAM (0xE0000-0xEFFFF) saved at the frames in DUMPS (comma list)
dofile(os.getenv("PLAY_LUA"))
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local dumps = {}
for f in string.gmatch(os.getenv("DUMPS"), "%d+") do dumps[tonumber(f)] = true end
local fr = 0
local cond = {}   -- COND="addr=cmp:val,...": every frame, the byte written val when it reads cmp (MiSTer's type 11 cheat)
for a, c, v in string.gmatch(os.getenv("COND") or "", "(%x+)=(%x+):(%x+)") do cond[#cond+1] = {tonumber(a,16), tonumber(c,16), tonumber(v,16)} end
_G.fd = emu.add_machine_frame_notifier(function()
  fr = fr + 1
  for _, c in ipairs(cond) do if mem:read_u8(c[1]) == c[2] then mem:write_u8(c[1], c[3]) end end
  if dumps[fr] and os.getenv("DUMPS") ~= "0" then
    local o = io.open(string.format("ram_%06d.bin", fr), "wb")
    local t = {}
    for a = 0xe0000, 0xeffff do t[#t+1] = string.char(mem:read_u8(a)) end
    o:write(table.concat(t)); o:close()
  end
  if fr == tonumber(os.getenv("END")) then manager.machine:exit() end
end)
