-- log the main CPU's sound commands (I/O port 0x00 byte writes) with the frame number
local out = io.open(os.getenv("SNDLOG") or "sndlog.txt", "w")
local frame = 0
local cpu = manager.machine.devices[":maincpu"]
local io_ = cpu.spaces["io"]
_G.tap = io_:install_write_tap(0x00, 0x01, "snd", function(offset, data, mask)
  if offset == 0 and (mask & 0xff) ~= 0 then out:write(string.format("%d %02x\n", frame, data & 0xff)); out:flush() end
end)
_G.fsub = emu.add_machine_frame_notifier(function() frame = frame + 1 end)
local s = {} for k,_ in pairs(cpu.state) do s[#s+1]=k end table.sort(s) print("state: " .. table.concat(s, " "))
