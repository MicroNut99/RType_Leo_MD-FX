-- one effect: the main CPU suspended at frame 400, the command (E_CMD, hex) written at frame 403, E_HOLD frames, exit
local cmd, hold = tonumber(os.getenv("E_CMD"), 16), tonumber(os.getenv("E_HOLD"))
local io_ = manager.machine.devices[":maincpu"].spaces["io"]
local frame = 0
_G.fsub = emu.add_machine_frame_notifier(function()
  frame = frame + 1
  if frame == 400 then manager.machine.debugger:command("suspend 0") end
  if frame == 403 then io_:write_u8(0x00, cmd) end
  if frame == 403 + hold then manager.machine:exit() end
end)
