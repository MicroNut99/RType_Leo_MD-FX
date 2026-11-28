-- sound-board survey: the main CPU suspended at frame 400, a state saved; each command played alone from that state
local first = tonumber(os.getenv("S_FIRST") or "0")
local last = tonumber(os.getenv("S_LAST") or "255")
local hold = tonumber(os.getenv("S_HOLD") or "480")   -- frames a command plays
local out = io.open(os.getenv("S_LOG") or "survey.txt", "w")
local io_ = manager.machine.devices[":maincpu"].spaces["io"]
local list = {}
if os.getenv("S_LIST") then for h in string.gmatch(os.getenv("S_LIST"), "[^,]+") do list[#list+1] = tonumber(h, 16) end
else for c = first, last do list[#list+1] = c end end
local idx = 1
local frame, cmd, t = 0, list[1], 0
local state = "boot"
_G.fsub = emu.add_machine_frame_notifier(function()
  frame = frame + 1
  if state == "boot" then
    if frame == 400 then manager.machine.debugger:command("suspend 0") end
    if frame == 402 then manager.machine:save("svbase") end
    if frame == 405 then state = "load"; t = 0 end
    return
  end
  t = t + 1
  if state == "load" then
    if t == 1 then manager.machine:load("svbase") end
    if t == 3 then io_:write_u8(0x00, cmd); out:write(string.format("%02x %d\n", cmd, frame)); out:flush(); state = "play"; t = 0 end
  elseif state == "play" and t >= hold then
    idx = idx + 1; cmd = list[idx]
    if cmd == nil then out:write(string.format("end %d\n", frame)); out:close(); manager.machine:exit() end
    state = "load"; t = 0
  end
end)
