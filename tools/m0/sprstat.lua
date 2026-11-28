-- the sprites a line, from MAME's sprite RAM (main CPU 0xF8000, the list length from sprite control word 0 as
-- m92_v.cpp's spritecontrol_w): for each frame the most 16-pixel sprite columns crossing one line (= GA22's 64-bit
-- reads for that line in the MiSTer core) and a histogram over all lines. Runs with play.lua's inputs (set PLAY=1).
local out = io.open(os.getenv("SPRLOG") or "sprstat.txt", "w")
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local hist = {} for i = 0, 40 do hist[i] = 0 end
local frame, fmax, worst, worstf = 0, 0, 0, 0
local tot = 0
_G.fs = emu.add_machine_frame_notifier(function()
  frame = frame + 1
  local sc = manager.machine.memory.shares[":spritecontrol"]
  local ctl = sc and sc:read_u16(0) or 0
  local mode = sc and sc:read_u16(4) or 0
  local n = 0x400
  if (mode & 0xff) == 8 then n = ((0x100 - (ctl & 0xff)) & 0xff) * 4 end
  local lines = {}
  for l = 0, 255 do lines[l] = 0 end
  local offs = 0
  while offs < n do
    local w0 = mem:read_u16(0xf8000 + offs * 2)
    local y = w0 & 0x1ff
    local numcols = 1 << ((w0 >> 11) & 3)
    local numrows = 1 << ((w0 >> 9) & 3)
    local layer = (w0 >> 13) & 7
    offs = offs + 4 * numcols
    if layer ~= 7 then
      y = 384 - 16 - y
      local top = y - (numrows - 1) * 16
      for l = math.max(top, 8), math.min(y + 15, 247) do lines[l - 8] = lines[l - 8] + numcols end
    end
  end
  local m = 0
  for l = 0, 239 do local c = lines[l]; if c > m then m = c end; local b = c // 5; if b > 40 then b = 40 end; hist[b] = hist[b] + 1; tot = tot + c end
  if m > worst then worst = m; worstf = frame end
  out:write(string.format("%d %d\n", frame, m))
  if frame % 3600 == 0 then out:flush() end
end)
_G.fe = emu.add_machine_stop_notifier(function()
  local t = {} for i = 0, 40 do t[#t + 1] = tostring(hist[i]) end
  out:write(string.format("# worst %d columns on one line (frame %d); mean %.2f a line; lines with 0-4, 5-9, ... 200+: %s\n", worst, worstf, tot / (frame * 240), table.concat(t, " ")))
  out:close()
end)
