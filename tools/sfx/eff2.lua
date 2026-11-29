-- two commands: E_CMD at frame 403, E_CMD2 at 403 + E_GAP (none if unset), E_HOLD frames in all
local cmd, hold = tonumber(os.getenv("E_CMD"), 16), tonumber(os.getenv("E_HOLD"))
local cmd2, gap = os.getenv("E_CMD2") and tonumber(os.getenv("E_CMD2"), 16), tonumber(os.getenv("E_GAP") or "60")
local io_ = manager.machine.devices[":maincpu"].spaces["io"]
local frame = 0
_G.fsub = emu.add_machine_frame_notifier(function()
  frame = frame + 1
  if frame == 400 then manager.machine.debugger:command("suspend 0") end
  if frame == 403 then io_:write_u8(0x00, cmd) end
  if cmd2 and frame == 403 + gap then io_:write_u8(0x00, cmd2) end
  if frame == 403 + hold then manager.machine:exit() end
end)
