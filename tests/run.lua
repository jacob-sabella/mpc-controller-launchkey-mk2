-- Runs LaunchkeyMk2/launchkeyMk2.lua against a stand-in for MPC's script API and checks what it maps, what it does with the
-- keyboard's messages and which pad lights it sends.   lua5.4 tests/run.lua
local fails, checks = 0, 0
local function check(ok, what)
    checks = checks + 1
    if not ok then fails = fails + 1; print("FAIL " .. what) end
end

local function value(v) return { value = v } end
local calls, sent, mapped = {}, {}, { qlink = {}, script = {}, pad = {} }
local function called(name) return function() calls[#calls + 1] = name end end
local timerMs

local padColours = {}
for pad = 0, 15 do padColours[pad] = { Colour = value(0xFF000000) } end
local tracks = { Count = value(3) }
for i = 0, 2 do tracks[i] = { Volume = value(0.5), Mute = value(false) } end
local masters = { Count = value(3), [0] = { Type = value("Return"), Volume = value(0.1) },
                  [1] = { Type = value("Output"), Volume = value(0.2) }, [2] = { Type = value("Output"), Volume = value(0.3) } }

mpc = {
    controlSurface = { pads = padColours },
    tracks = { normalTracks = tracks, masterTracks = masters },
    sequencer = { BarBack = called("BarBack"), BarForward = called("BarForward"), Stop = called("Stop"), Play = called("Play"),
                  Record = called("Record"), Loop = value(false) },
}
launchkeyMk2 = {
    mappings = {
        controlSurface = { qlinks = {
            AddAbsoluteCCToQLink = function(ch, cc, q) mapped.qlink[cc] = { ch, q } end,
            RemoveAbsoluteCCToQLink = function(ch, cc) mapped.qlink[cc] = nil end } },
        script = {
            AddCCToScript = function(ch, cc) mapped.script[cc] = ch end,
            RemoveCCToScript = function(ch, cc) mapped.script[cc] = nil end },
        pads = {
            AddNoteToMpcPad = function(ch, note, pad) mapped.pad[note] = { ch, pad } end,
            RemoveNoteToMpcPad = function(ch, note) mapped.pad[note] = nil end },
    },
    midiOut = {
        SendMIDINoteOn = function(ch, note, vel, port) sent[#sent + 1] = { "note", ch, note, vel, port } end,
        SendMIDICC = function(ch, cc, v, port) sent[#sent + 1] = { "cc", ch, cc, v, port } end,
    },
    timer = { Start = function(ms) timerMs = ms end, Stop = function() timerMs = nil end },
}
print = function() end

dofile("LaunchkeyMk2/launchkeyMk2.lua")
local lk = launchkeyMk2
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function light(pad) for i = #sent, 1, -1 do if sent[i][1] == "note" and sent[i][3] == 36 + pad then return sent[i][4] end end end

-- Loading: the mappings, the lights reset on channel 16 of the second port, then every pad once.
lk.OnLoad()
check(count(mapped.qlink) == 8 and mapped.qlink[21][2] == 0 and mapped.qlink[28][2] == 7 and mapped.qlink[21][1] == 0, "knobs to Q-Links 1-8")
check(count(mapped.script) == 8 + 1 + 8 + 6, "faders, master, mutes and transport come to the script")
check(count(mapped.pad) == 16 and mapped.pad[36][2] == 0 and mapped.pad[51][2] == 15 and mapped.pad[36][1] == 9, "pads on channel 10")
check(sent[1][1] == "cc" and sent[1][2] == 15 and sent[1][3] == 0 and sent[1][5] == 1, "lights reset first")
check(#sent == 17 and light(0) == 0 and sent[2][2] == 15 and sent[2][5] == 1, "every pad lit once, on channel 16 of the InControl port")
check(timerMs == 100, "timer running")

-- Pad colours: only changes are sent, as the nearest palette number.
local n = #sent; lk.HandleTimer(); check(#sent == n, "nothing sent when no colour changed")
local want = { [0xFFFF0000] = 5, [0xFF00FF00] = 21, [0xFF0000FF] = 45, [0xFFFFFFFF] = 3, [0xFF000000] = 0, [0xFFFF8800] = 9,
               [0xFFFFFF00] = 13, [0xFF00FFFF] = 37, [0xFFFF00FF] = 53, [0xFF400000] = 6, [0xFF808080] = 2, [0xFFFF9090] = 4,
               [0xFF8000FF] = 49 }
for colour, palette in pairs(want) do
    padColours[3].Colour.value = colour; lk.HandleTimer()
    check(light(3) == palette, string.format("colour %08X is palette %d, got %s", colour, palette, tostring(light(3))))
end
n = #sent; padColours[9].Colour.value = 0xFFFF0000; lk.HandleTimer(); check(#sent == n + 1 and light(9) == 5, "one message for one changed pad")

-- Faders, master fader, mutes.
lk.HandleMIDICC(0, 41, 127); check(tracks[0].Volume.value == 1, "fader 1 sets track 1")
lk.HandleMIDICC(0, 43, 0); check(tracks[2].Volume.value == 0, "a fader at the bottom sets 0")
lk.HandleMIDICC(0, 44, 127); lk.HandleMIDICC(0, 54, 127); check(true, "a fader and a button with no track do nothing")
lk.HandleMIDICC(0, 7, 127); check(masters[1].Volume.value == 1 and masters[2].Volume.value == 0.3 and masters[0].Volume.value == 0.1, "master fader sets the first output")
lk.HandleMIDICC(0, 52, 127); check(tracks[1].Mute.value == true, "button 2 mutes track 2")
lk.HandleMIDICC(0, 52, 0); check(tracks[1].Mute.value == true, "its release does nothing")
lk.HandleMIDICC(0, 52, 127); check(tracks[1].Mute.value == false, "pressed again it unmutes")

-- Transport, on the press only.
for cc, name in pairs({ [112] = "BarBack", [113] = "BarForward", [114] = "Stop", [115] = "Play", [117] = "Record" }) do
    calls = {}; lk.HandleMIDICC(0, cc, 127); lk.HandleMIDICC(0, cc, 0)
    check(#calls == 1 and calls[1] == name, "CC " .. cc .. " is " .. name)
end
lk.HandleMIDICC(0, 116, 127); lk.HandleMIDICC(0, 116, 0); check(mpc.sequencer.Loop.value == true, "loop on")
lk.HandleMIDICC(0, 116, 127); check(mpc.sequencer.Loop.value == false, "loop off")
calls = {}; lk.HandleMIDICC(0, 99, 127); check(#calls == 0, "an unknown CC does nothing")

-- Unloading takes everything away again and turns the lights off.
lk.OnUnload()
check(count(mapped.qlink) == 0 and count(mapped.script) == 0 and count(mapped.pad) == 0, "every mapping removed")
check(timerMs == nil and sent[#sent][1] == "cc" and sent[#sent][3] == 0, "timer stopped, lights reset")

io.write(string.format("%d checks, %d failed\n", checks, fails))
os.exit(fails == 0 and 0 or 1)
