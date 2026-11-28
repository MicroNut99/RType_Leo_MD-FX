-- an unattended play for the sound log: a coin, start, fire held on and off, the stick swept; the MiSTer .mra's
-- cheats (infinite lives, invincibility) poked every frame so the run goes through the stages. Logs the main CPU's
-- sound commands (C), the sound CPU's answers (R) and the main CPU's reads of them (r), and the stage byte if given.
local out = io.open(os.getenv("SNDLOG") or "play.txt", "w")
local pokes = {}   -- "addr=val,addr=val" (bytes, main CPU addresses)
for a, v in string.gmatch(os.getenv("POKES") or "", "(%x+)=(%x+)") do pokes[#pokes+1] = {tonumber(a,16), tonumber(v,16)} end
local watch = os.getenv("WATCH") and tonumber(os.getenv("WATCH"), 16)
local frame = 0
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local ports = manager.machine.ioport.ports
local function field(p, n) return ports[p] and ports[p].fields[n] end
local coin, start = field(":COINS_DSW3", "Coin 1"), field(":COINS_DSW3", "1 Player Start")
local b1, b2 = field(":P1_P2", "P1 Button 1"), field(":P1_P2", "P1 Button 2")
local up, down, left, right = field(":P1_P2", "P1 Up"), field(":P1_P2", "P1 Down"), field(":P1_P2", "P1 Left"), field(":P1_P2", "P1 Right")
_G.t1 = manager.machine.devices[":maincpu"].spaces["io"]:install_write_tap(0x00, 0x01, "snd", function(o, d, m)
  if o == 0 and (m & 0xff) ~= 0 then out:write(string.format("%d C %02x\n", frame, d & 0xff)) end end)
_G.t2 = manager.machine.devices[":soundcpu"].spaces["program"]:install_write_tap(0xa8046, 0xa8047, "rep", function(o, d, m)
  out:write(string.format("%d R %02x\n", frame, d & 0xff)) end)
_G.t3 = manager.machine.devices[":maincpu"].spaces["io"]:install_read_tap(0x08, 0x09, "rrd", function(o, d, m)
  out:write(string.format("%d r %02x\n", frame, d & 0xff)) return d end)
local last_w = -1
if not (coin and start and b1 and up) then print('play.lua: an input field not found') end
_G.f = emu.add_machine_frame_notifier(function()
  frame = frame + 1
  if frame > (tonumber(os.getenv("POKE_FROM") or "1200")) then for _, p in ipairs(pokes) do mem:write_u8(p[1], p[2]) end end
  if watch then local v = mem:read_u8(watch); if v ~= last_w then out:write(string.format("%d W %02x\n", frame, v)); last_w = v end end
  local function set(f, v) if f then f:set_value(v) end end
  set(coin, (frame % 3000 >= 600 and frame % 3000 < 606) and 1 or 0)
  set(start, (frame % 3000 >= 700 and frame % 3000 < 706) and 1 or 0)
  set(b1, (frame % 8 < 4) and 1 or 0)
  set(b2, (frame % 600 < 120) and 1 or 0)          -- held: the charge shot / jump
  local ph = (frame // 180) % 4
  set(up, ph == 0 and 1 or 0); set(down, ph == 2 and 1 or 0)
  if os.getenv("RUN_RIGHT") then   -- a run-and-gun: right most of the time, a step back now and then
    set(right, (frame // 60) % 8 ~= 7 and 1 or 0); set(left, (frame // 60) % 8 == 7 and 1 or 0)
  else
    set(right, (frame // 90) % 3 == 0 and 1 or 0); set(left, (frame // 90) % 3 == 1 and 1 or 0)
  end
  out:flush()
end)
