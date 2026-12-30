-----------------------------------------------------------------------------------------------
-- launchkeyMk2.lua
-- https://github.com/jacob-sabella/mpc-controller-launchkey-mk2
-- SPDX-License-Identifier: MIT
--
-- Novation Launchkey MK2 (25/49/61) on an MPC:
--   * 8 knobs            -> Q-Links 1-8 (absolute)
--   * 8 faders           -> volume of tracks 1-8 (the level follows the fader at once)
--   * master fader       -> main output volume
--   * 8 buttons below    -> mute of tracks 1-8
--   * button below the master fader -> mute of the main output, lit while muted
--   * fader InControl button -> faders and mute buttons on tracks 9-16 while it is lit
--   * transport buttons  -> bar back / bar forward / stop / play / loop / record
--   * track buttons      -> previous / next track
--   * round buttons      -> pad bank up / down, lit in the colour of the bank (dark when there is no further bank)
--   * 16 pads            -> MPC pads 1-16 of the current bank, lit in the MPC's pad colours
--                           (left 2x4 block = pads 1-8, right 2x4 block = pads 9-16)
-- Keys, pitch and mod wheels are left unmapped, so they play tracks as usual.
-----------------------------------------------------------------------------------------------

----------------------------------------- CONSTANTS -------------------------------------------

local controlChannel = 0;              -- zero-based: MIDI channel 1
local inControlChannel = 15;           -- MIDI channel 16, on the InControl port
local controlChannels = { controlChannel, inControlChannel };

local knobCCs = { 21, 22, 23, 24, 25, 26, 27, 28 };
local faderCCs = { 41, 42, 43, 44, 45, 46, 47, 48 };
local masterFaderCC = 7;
local muteButtonCCs = { 51, 52, 53, 54, 55, 56, 57, 58 };
local masterMuteCC = 59;               -- its light is the same number
local tracksPerBank = 8;

local trackLeftCC = 103;
local trackRightCC = 102;
local bankUpCC = 104;                  -- upper round button; its light is the same number
local bankDownCC = 105;                -- lower round button
local roundButtonChannels = { 0, 9, 15 };  -- the guide does not say which one they send on
local lastPadBank = 7;                 -- banks are 0 to 7, A to H
-- Palette numbers for banks A to H: red, orange, yellow, green, cyan, blue, purple, pink.
local bankLights = { 5, 9, 13, 21, 37, 45, 49, 57 };

-- Notes on the InControl port that switch a mode on (velocity 127) or off (0). The keyboard sends them back, and sends
-- them when an InControl button is pressed. Novation's guide has the buttons working in extended mode, so the script turns it on.
local extendedModeNote = 12;
local knobModeNote = 13;
local faderModeNote = 14;
local padModeNote = 15;
local modeNotes = { extendedModeNote, knobModeNote, faderModeNote, padModeNote };

local rewindCC = 112;
local forwardCC = 113;
local stopCC = 114;
local playCC = 115;
local loopCC = 116;
local recordCC = 117;
local transportCCs = { rewindCC, forwardCC, stopCC, playCC, loopCC, recordCC };

local padChannel = 9;                  -- the pads send on MIDI channel 10
local firstPadNote = 36;               -- pad n (zero-based, MPC order) sends and is lit by note 36 + n
local numPads = 16;

local inControlPortIndex = 1;          -- second output line of the .ini
local lightChannel = 15;               -- lights are set on MIDI channel 16
local resetLightsCC = 0;
local lightPollMs = 100;

-- The keyboard takes a palette number, not RGB. From number 4 on the palette runs in groups of
-- four per hue: pale, full, dim, dimmer. These are the first number of each group and its hue.
local paletteHues = {
    { 4, 0 }, { 8, 20 }, { 12, 60 }, { 16, 88 }, { 20, 120 }, { 28, 140 }, { 32, 156 },
    { 36, 200 }, { 40, 220 }, { 44, 240 }, { 48, 272 }, { 52, 300 }, { 56, 330 },
};
local paletteDarkGrey = 1;
local paletteLightGrey = 2;
local paletteWhite = 3;


------------------------------------- SHARED VARIABLES ----------------------------------------

local faderForCC = {};                 -- cc -> zero-based position in the bank
local muteForCC = {};                  -- cc -> zero-based position in the bank
local firstTrack = 0;                  -- zero-based track of fader 1: 0 or tracksPerBank
local shownMasterMute = nil;           -- master mute light last sent
local shownBank = nil;                 -- pad bank the round buttons were last lit for
local shownLight = {};                 -- zero-based pad -> palette number last sent

----------------------------------------- FUNCTIONS -------------------------------------------

local function resetState()
    faderForCC = {};
    muteForCC = {};
    firstTrack = 0;
    shownMasterMute = nil;
    shownBank = nil;
    shownLight = {};
    for i, cc in ipairs(faderCCs) do
        faderForCC[cc] = i - 1;
    end
    for i, cc in ipairs(muteButtonCCs) do
        muteForCC[cc] = i - 1;
    end
end

-- Nearest palette number for an MPC pad colour (an ARGB integer).
local function paletteFor(colour)
    local r = ((colour >> 16) & 0xFF) / 255;
    local g = ((colour >> 8) & 0xFF) / 255;
    local b = (colour & 0xFF) / 255;
    local high = math.max(r, g, b);
    local low = math.min(r, g, b);

    if high < 0.06 then
        return 0;
    end

    local spread = high - low;
    if spread / high < 0.2 then
        if high > 0.75 then
            return paletteWhite;
        elseif high > 0.35 then
            return paletteLightGrey;
        end
        return paletteDarkGrey;
    end

    local hue;
    if high == r then
        hue = 60 * (((g - b) / spread) % 6);
    elseif high == g then
        hue = 60 * ((b - r) / spread + 2);
    else
        hue = 60 * ((r - g) / spread + 4);
    end

    local group = paletteHues[1][1];
    local nearest = 360;
    for _, entry in ipairs(paletteHues) do
        local distance = math.abs(hue - entry[2]);
        if distance > 180 then
            distance = 360 - distance;
        end
        if distance < nearest then
            nearest = distance;
            group = entry[1];
        end
    end

    if high > 0.6 then
        if spread / high < 0.5 then
            return group;              -- pale
        end
        return group + 1;              -- full
    elseif high > 0.25 then
        return group + 2;
    end
    return group + 3;
end

local function updatePadLights()
    for pad = 0, numPads - 1 do
        local light = paletteFor(mpc.controlSurface.pads[pad].Colour.value);
        if shownLight[pad] ~= light then
            shownLight[pad] = light;
            launchkeyMk2.midiOut.SendMIDINoteOn(lightChannel, firstPadNote + pad, light, inControlPortIndex);
        end
    end
end

local function clearPadLights()
    launchkeyMk2.midiOut.SendMIDICC(lightChannel, resetLightsCC, 0, inControlPortIndex);
    shownLight = {};
end

local function updateBankLights()
    local bank = mpc.controlSurface.pads.CurrentBank.value;
    if shownBank ~= bank then
        shownBank = bank;
        local light = bankLights[bank + 1] or 0;
        launchkeyMk2.midiOut.SendMIDICC(lightChannel, bankUpCC, bank < lastPadBank and light or 0, inControlPortIndex);
        launchkeyMk2.midiOut.SendMIDICC(lightChannel, bankDownCC, bank > 0 and light or 0, inControlPortIndex);
    end
end

local function changeBank(step)
    local bank = mpc.controlSurface.pads.CurrentBank.value + step;
    if bank >= 0 and bank <= lastPadBank then
        mpc.controlSurface.pads.CurrentBank.value = bank;
        updateBankLights();
    end
end

local function mainOutput()
    local masters = mpc.tracks.masterTracks;
    for i = 0, masters.Count.value - 1 do
        if masters[i].Type.value == "Output" then
            return masters[i];
        end
    end
    return nil;
end

local function updateMasterMuteLight()
    local output = mainOutput();
    local muted = output ~= nil and output.Mute.value;
    if shownMasterMute ~= muted then
        shownMasterMute = muted;
        launchkeyMk2.midiOut.SendMIDICC(lightChannel, masterMuteCC, muted and 127 or 0, inControlPortIndex);
    end
end

local function setMode(note, on)
    launchkeyMk2.midiOut.SendMIDINoteOn(inControlChannel, note, on and 127 or 0, inControlPortIndex);
end

local function handleMode(note, on)
    if note == faderModeNote then
        firstTrack = on and tracksPerBank or 0;
    elseif on and (note == knobModeNote or note == padModeNote) then
        setMode(note, false);          -- these have no second layer: straight back to normal
    end
    if note ~= knobModeNote then
        -- The keyboard drops lights when it changes mode: send them all again on the next timer.
        shownLight = {};
        shownMasterMute = nil;
        shownBank = nil;
    end
end

local function handleFader(trackIndex, value)
    if trackIndex < mpc.tracks.normalTracks.Count.value then
        mpc.tracks.normalTracks[trackIndex].Volume.value = value / 127;
    end
end

local function handleMasterFader(value)
    local output = mainOutput();
    if output ~= nil then
        output.Volume.value = value / 127;
    end
end

local function handleMasterMute()
    local output = mainOutput();
    if output ~= nil then
        output.Mute.value = not output.Mute.value;
        updateMasterMuteLight();
    end
end

local function handleMute(trackIndex)
    if trackIndex < mpc.tracks.normalTracks.Count.value then
        local mute = mpc.tracks.normalTracks[trackIndex].Mute;
        mute.value = not mute.value;
    end
end

local function handleTransport(cc)
    if cc == rewindCC then
        mpc.sequencer.BarBack();
    elseif cc == forwardCC then
        mpc.sequencer.BarForward();
    elseif cc == stopCC then
        mpc.sequencer.Stop();
    elseif cc == playCC then
        mpc.sequencer.Play();
    elseif cc == loopCC then
        mpc.sequencer.Loop.value = not mpc.sequencer.Loop.value;
    elseif cc == recordCC then
        mpc.sequencer.Record();
    end
end

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from MPC ---------------------------

function launchkeyMk2.HandleMIDINoteOn(channel, note, velocity)
    if channel == inControlChannel then
        handleMode(note, velocity > 0);
    end
end

function launchkeyMk2.HandleMIDINoteOff(channel, note, velocity)
    if channel == inControlChannel then
        handleMode(note, false);
    end
end

function launchkeyMk2.HandleMIDICC(channel, cc, value)
    if cc == masterFaderCC then
        handleMasterFader(value);
        return;
    end

    local faderIndex = faderForCC[cc];
    if faderIndex ~= nil then
        handleFader(firstTrack + faderIndex, value);
        return;
    end

    -- Buttons send 127 on press and 0 on release: act on the press only.
    if value == 0 then
        return;
    end

    local muteIndex = muteForCC[cc];
    if muteIndex ~= nil then
        handleMute(firstTrack + muteIndex);
    elseif cc == masterMuteCC then
        handleMasterMute();
    elseif cc == trackLeftCC then
        mpc.tracks.currentTrack.Previous();
    elseif cc == trackRightCC then
        mpc.tracks.currentTrack.Next();
    elseif cc == bankUpCC then
        changeBank(1);
    elseif cc == bankDownCC then
        changeBank(-1);
    else
        handleTransport(cc);
    end
end

function launchkeyMk2.HandleMIDISysex(sysexChars)
end

function launchkeyMk2.HandleTimer()
    updatePadLights();
    updateBankLights();
    updateMasterMuteLight();
end

function launchkeyMk2.OnLoad()
    resetState();

    for i, cc in ipairs(knobCCs) do
        launchkeyMk2.mappings.controlSurface.qlinks.AddAbsoluteCCToQLink(controlChannel, cc, i - 1);
    end

    for _, channel in ipairs(controlChannels) do
        for _, cc in ipairs(faderCCs) do
            launchkeyMk2.mappings.script.AddCCToScript(channel, cc);
        end
        launchkeyMk2.mappings.script.AddCCToScript(channel, masterFaderCC);
        for _, cc in ipairs(muteButtonCCs) do
            launchkeyMk2.mappings.script.AddCCToScript(channel, cc);
        end
        launchkeyMk2.mappings.script.AddCCToScript(channel, masterMuteCC);
        launchkeyMk2.mappings.script.AddCCToScript(channel, trackLeftCC);
        launchkeyMk2.mappings.script.AddCCToScript(channel, trackRightCC);
        for _, cc in ipairs(transportCCs) do
            launchkeyMk2.mappings.script.AddCCToScript(channel, cc);
        end
    end
    for _, channel in ipairs(roundButtonChannels) do
        launchkeyMk2.mappings.script.AddCCToScript(channel, bankUpCC);
        launchkeyMk2.mappings.script.AddCCToScript(channel, bankDownCC);
    end
    for _, note in ipairs(modeNotes) do
        launchkeyMk2.mappings.script.AddNoteToScript(inControlChannel, note);
    end

    for pad = 0, numPads - 1 do
        launchkeyMk2.mappings.pads.AddNoteToMpcPad(padChannel, firstPadNote + pad, pad);
    end

    setMode(extendedModeNote, true);
    setMode(knobModeNote, false);
    setMode(faderModeNote, false);
    setMode(padModeNote, false);

    -- Pad colours cannot be listened to, so they are read on a timer.
    clearPadLights();
    updatePadLights();
    updateBankLights();
    updateMasterMuteLight();
    launchkeyMk2.timer.Start(lightPollMs);

    print("launchkeyMk2: loaded");
end

function launchkeyMk2.OnUnload()
    launchkeyMk2.timer.Stop();
    clearPadLights();
    setMode(extendedModeNote, false);  -- also turns the master mute light off

    for pad = 0, numPads - 1 do
        launchkeyMk2.mappings.pads.RemoveNoteToMpcPad(padChannel, firstPadNote + pad);
    end

    for _, cc in ipairs(knobCCs) do
        launchkeyMk2.mappings.controlSurface.qlinks.RemoveAbsoluteCCToQLink(controlChannel, cc);
    end

    for _, channel in ipairs(controlChannels) do
        for _, cc in ipairs(faderCCs) do
            launchkeyMk2.mappings.script.RemoveCCToScript(channel, cc);
        end
        launchkeyMk2.mappings.script.RemoveCCToScript(channel, masterFaderCC);
        for _, cc in ipairs(muteButtonCCs) do
            launchkeyMk2.mappings.script.RemoveCCToScript(channel, cc);
        end
        launchkeyMk2.mappings.script.RemoveCCToScript(channel, masterMuteCC);
        launchkeyMk2.mappings.script.RemoveCCToScript(channel, trackLeftCC);
        launchkeyMk2.mappings.script.RemoveCCToScript(channel, trackRightCC);
        for _, cc in ipairs(transportCCs) do
            launchkeyMk2.mappings.script.RemoveCCToScript(channel, cc);
        end
    end
    for _, channel in ipairs(roundButtonChannels) do
        launchkeyMk2.mappings.script.RemoveCCToScript(channel, bankUpCC);
        launchkeyMk2.mappings.script.RemoveCCToScript(channel, bankDownCC);
    end
    for _, note in ipairs(modeNotes) do
        launchkeyMk2.mappings.script.RemoveNoteToScript(inControlChannel, note);
    end
end
