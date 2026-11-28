-- MAME's pictures for the bench to compare with: every FR_EVERY-th frame up to FR_LAST as a PPM (the screen's
-- visible area, 320 x 240), and from FR_HASH_FROM on each frame's hash (FNV-1a 64 over 0x00RRGGBB a pixel, as
-- fpga/sim/tb.cpp) in hash.txt.
local every = tonumber(os.getenv("FR_EVERY") or "50")
local last = tonumber(os.getenv("FR_LAST") or "900")
local hfrom = tonumber(os.getenv("FR_HASH_FROM") or "999999999")
local dir = os.getenv("FR_DIR") or "."
local scr = manager.machine.screens[":screen"]
local hf = io.open(dir .. "/hash.txt", "w")
local frame = 0
_G.f = emu.add_machine_frame_notifier(function()
  local w, h = scr.width, scr.height
  frame = frame + 1
  local px
  if frame % every == 0 or frame >= hfrom then px = scr:pixels() end
  if frame >= hfrom then
    local hv = -3750763034362895579
    local up = string.unpack
    for i = 0, w * h - 1 do
      local v = up("<I4", px, i * 4 + 1) & 0xffffff
      hv = (hv ~ v) * 1099511628211
    end
    hf:write(string.format("%d %016x %d\n", frame, hv, h)); hf:flush()
  end
  if frame % every == 0 then
    local f = io.open(string.format("%s/m%05d.ppm", dir, frame), "wb")
    f:write(string.format("P6 %d %d 255\n", w, h))
    local t = {}
    for i = 0, w * h - 1 do
      local b, g, r = px:byte(i * 4 + 1, i * 4 + 3)
      t[#t + 1] = string.char(r, g, b)
      if #t == 4096 then f:write(table.concat(t)); t = {} end
    end
    f:write(table.concat(t)); f:close()
  end
  if frame >= last then hf:close(); manager.machine:exit() end
end)
