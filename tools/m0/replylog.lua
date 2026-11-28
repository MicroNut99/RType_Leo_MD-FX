-- the sound CPU's answers to the main CPU (soundlatch2, sound CPU 0xa8046) and the main CPU's commands, with frames
local out = io.open(os.getenv("SNDLOG") or "replylog.txt", "w")
local frame = 0
_G.t1 = manager.machine.devices[":maincpu"].spaces["io"]:install_write_tap(0x00, 0x01, "snd", function(o, d, m)
  if o == 0 and (m & 0xff) ~= 0 then out:write(string.format("%d C %02x\n", frame, d & 0xff)) end end)
_G.t2 = manager.machine.devices[":soundcpu"].spaces["program"]:install_write_tap(0xa8046, 0xa8047, "rep", function(o, d, m)
  out:write(string.format("%d R %04x %04x\n", frame, d, m)) end)
_G.t3 = manager.machine.devices[":maincpu"].spaces["io"]:install_read_tap(0x08, 0x09, "rrd", function(o, d, m)
  out:write(string.format("%d r %04x\n", frame, d)) return d end)
_G.f = emu.add_machine_frame_notifier(function() frame = frame + 1 end)
