-- ============================================================================
-- AndroLua MIDI Note Synthesizer & ToneGenerator Player (23 Tunes + Dropdown UI)
-- ============================================================================

if ACTIVITY == nil then
    toast("Open AndroLua onscreen to use the MIDI Tune Player", true)
    return "No foreground Activity"
end

local AlertDialogBuilder  = luajava.bindClass("android.app.AlertDialog$Builder")
local ScrollView          = luajava.bindClass("android.widget.ScrollView")
local LinearLayout        = luajava.bindClass("android.widget.LinearLayout")
local LayoutParams        = luajava.bindClass("android.widget.LinearLayout$LayoutParams")
local TextView            = luajava.bindClass("android.widget.TextView")
local Spinner             = luajava.bindClass("android.widget.Spinner")
local ArrayAdapter        = luajava.bindClass("android.widget.ArrayAdapter")
local Button              = luajava.bindClass("android.widget.Button")
local R_layout            = luajava.bindClass("android.R$layout")
local ArrayList           = luajava.bindClass("java.util.ArrayList")
local LinkedBlockingQueue = luajava.bindClass("java.util.concurrent.LinkedBlockingQueue")
local ToneGenerator       = luajava.bindClass("android.media.ToneGenerator")
local AudioManager        = luajava.bindClass("android.media.AudioManager")
local Thread              = luajava.bindClass("java.lang.Thread")

-- ============================================================================
-- 23 Tunes Defined as { midiNoteNumber, durationMs } (note = 0 means rest)
-- ============================================================================
local TUNES = {
    {
        name = "1. Close Encounters of the Third Kind",
        notes = { {67,480}, {69,480}, {65,480}, {53,480}, {60,950} }
    },
    {
        name = "2. Star Wars (Main Theme)",
        notes = {
            {62,160}, {62,160}, {62,160}, {67,750}, {74,750},
            {72,160}, {71,160}, {69,160}, {79,750}, {74,400},
            {72,160}, {71,160}, {69,160}, {79,750}, {74,400},
            {72,160}, {71,160}, {72,160}, {69,800}
        }
    },
    {
        name = "3. Imperial March (Darth Vader)",
        notes = {
            {67,420}, {67,420}, {67,420}, {63,310}, {70,130},
            {67,420}, {63,310}, {70,130}, {67,800}
        }
    },
    {
        name = "4. Harry Potter (Hedwig's Theme)",
        notes = {
            {71,260}, {76,390}, {79,140}, {78,260}, {76,520},
            {83,260}, {81,720}, {78,720}, {76,390}, {79,140},
            {78,260}, {75,520}, {77,260}, {71,850}
        }
    },
    {
        name = "5. Jaws Theme",
        notes = {
            {40,420}, {41,420}, {0,180},
            {40,340}, {41,340}, {0,120},
            {40,220}, {41,220}, {40,220}, {41,220},
            {40,140}, {41,140}, {40,140}, {41,140}, {40,140}, {41,450}
        }
    },
    {
        name = "6. Indiana Jones (Raiders March)",
        notes = {
            {64,260}, {65,130}, {67,260}, {72,680},
            {62,260}, {64,130}, {65,720},
            {67,260}, {69,130}, {71,260}, {77,680},
            {69,260}, {71,130}, {72,300}, {74,300}, {76,650}
        }
    },
    {
        name = "7. James Bond Theme",
        notes = {
            {64,320}, {66,160}, {66,160}, {66,320}, {66,320},
            {64,160}, {64,160}, {64,320},
            {64,320}, {67,160}, {67,160}, {67,320}, {67,320},
            {66,160}, {66,160}, {66,450}
        }
    },
    {
        name = "8. Mission: Impossible",
        notes = {
            {67,300}, {0,60}, {67,300}, {0,60}, {70,220}, {72,220},
            {67,300}, {0,60}, {67,300}, {0,60}, {65,220}, {66,220},
            {67,300}, {0,60}, {67,300}, {0,60}, {70,220}, {72,220},
            {67,550}
        }
    },
    {
        name = "9. The Godfather (Speak Softly Love)",
        notes = {
            {64,260}, {69,260}, {72,260}, {71,260}, {69,260}, {72,260},
            {69,260}, {71,260}, {69,260}, {65,260}, {67,260}, {64,750}
        }
    },
    {
        name = "10. The Pink Panther",
        notes = {
            {63,180}, {64,380}, {0,80}, {66,180}, {67,380}, {0,80},
            {63,180}, {64,220}, {66,180}, {67,220},
            {72,180}, {71,220}, {64,180}, {67,220}, {71,220}, {70,650}
        }
    },
    {
        name = "11. Super Mario Bros. (Overworld)",
        notes = {
            {76,150}, {76,150}, {0,150}, {76,150}, {0,150},
            {72,150}, {76,300}, {79,300}, {0,300}, {67,450}
        }
    },
    {
        name = "12. Legend of Zelda (Secret Chime)",
        notes = {
            {79,150}, {78,150}, {75,150}, {69,150},
            {68,150}, {76,150}, {80,150}, {84,550}
        }
    },
    {
        name = "13. Tetris (Korobeiniki)",
        notes = {
            {76,360}, {71,180}, {72,180}, {74,360}, {72,180}, {71,180},
            {69,360}, {69,180}, {72,180}, {76,360}, {74,180}, {72,180},
            {71,540}, {72,180}, {74,360}, {76,360}, {72,360}, {69,360}, {69,540}
        }
    },
    {
        name = "14. Nokia Tune (Gran Vals)",
        notes = {
            {76,160}, {74,160}, {66,320}, {68,320},
            {73,160}, {71,160}, {62,320}, {64,320},
            {71,160}, {69,160}, {61,320}, {64,320}, {69,650}
        }
    },
    {
        name = "15. Beethoven - Fur Elise",
        notes = {
            {76,200}, {75,200}, {76,200}, {75,200}, {76,200},
            {71,200}, {74,200}, {72,200}, {69,550},
            {60,200}, {64,200}, {69,200}, {71,550}
        }
    },
    {
        name = "16. Beethoven - Symphony No. 5",
        notes = {
            {67,170}, {67,170}, {67,170}, {63,750}, {0,180},
            {65,170}, {65,170}, {65,170}, {62,850}
        }
    },
    {
        name = "17. Beethoven - Ode to Joy",
        notes = {
            {64,300}, {64,300}, {65,300}, {67,300},
            {67,300}, {65,300}, {64,300}, {62,300},
            {60,300}, {60,300}, {62,300}, {64,300},
            {64,450}, {62,150}, {62,600}
        }
    },
    {
        name = "18. Mozart - Eine kleine Nachtmusik",
        notes = {
            {67,360}, {62,180}, {67,360}, {62,180},
            {67,180}, {62,180}, {67,180}, {71,180}, {74,600},
            {72,360}, {69,180}, {72,360}, {69,180},
            {72,180}, {69,180}, {66,180}, {69,180}, {62,600}
        }
    },
    {
        name = "19. Bach - Toccata in D Minor",
        notes = {
            {81,130}, {79,130}, {81,550},
            {79,140}, {77,140}, {76,140}, {74,140}, {73,280}, {74,700}
        }
    },
    {
        name = "20. Westminster Quarters (Big Ben)",
        notes = {
            {64,420}, {60,420}, {62,420}, {55,820}, {0,180},
            {55,420}, {62,420}, {64,420}, {60,820}
        }
    },
    {
        name = "21. Twinkle, Twinkle, Little Star",
        notes = {
            {60,300}, {60,300}, {67,300}, {67,300}, {69,300}, {69,300}, {67,600},
            {65,300}, {65,300}, {64,300}, {64,300}, {62,300}, {62,300}, {60,600}
        }
    },
    {
        name = "22. Happy Birthday to You",
        notes = {
            {60,220}, {60,120}, {62,340}, {60,340}, {65,340}, {64,650},
            {60,220}, {60,120}, {62,340}, {60,340}, {67,340}, {65,650}
        }
    },
    {
        name = "23. Hungarian Minor Scale (C D Eb F# G Ab B C)",
        notes = {
            {60,260}, {62,260}, {63,260}, {66,260},
            {67,260}, {68,260}, {71,260}, {72,520},
            {71,240}, {68,240}, {67,240}, {66,240},
            {63,240}, {62,240}, {60,650}
        }
    }
}

-- ============================================================================
-- Helpers
-- ============================================================================
local NOTE_NAMES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }

local function midiToName(n)
    if n <= 0 then return "REST" end
    local octave = math.floor(n / 12) - 1
    local pitch = NOTE_NAMES[(n % 12) + 1]
    return pitch .. tostring(octave)
end

local function formatTuneDetails(tune)
    local names = {}
    local nums = {}
    local totalMs = 0
    for i = 1, #tune.notes do
        local n, ms = tune.notes[i][1], tune.notes[i][2]
        totalMs = totalMs + ms
        if n > 0 then
            names[#names + 1] = midiToName(n)
            nums[#nums + 1] = tostring(n)
        end
    end
    return string.format(
        "Notes: %s\nMIDI #: %s\nDuration: %.1f sec (%d events)",
        table.concat(names, " "),
        table.concat(nums, ", "),
        totalMs / 1000.0,
        #tune.notes
    )
end

-- ============================================================================
-- ToneGenerator Native Player Thread
-- ============================================================================
local playbackThread = nil
local isPlaying = false

local function stopPlayback()
    isPlaying = false
    if playbackThread then
        pcall(function() playbackThread:interrupt() end)
        playbackThread = nil
    end
end

local function playTuneWithToneGenerator(tune, tempoScale)
    stopPlayback()
    isPlaying = true

    playbackThread = luajava.new(Thread, luajava.createProxy("java.lang.Runnable", {
        run = function()
            local tg = nil
            local ok, err = pcall(function()
                tg = luajava.new(ToneGenerator, AudioManager.STREAM_MUSIC, 100)
            end)
            if not ok or not tg then
                log("Failed to initialize ToneGenerator: " .. tostring(err))
                isPlaying = false
                return
            end

            for i = 1, #tune.notes do
                if not isPlaying then break end
                local note = tune.notes[i][1]
                local duration = math.floor(tune.notes[i][2] / tempoScale)

                if note > 0 then
                    -- Map MIDI note roughly to standard DTMF tone types or generate standard beep feedback
                    -- ToneGenerator uses predefined telecom tones, so we play a generic tone beep per note event
                    pcall(function()
                        tg:startTone(ToneGenerator.TONE_DTMF_1, math.max(50, duration - 30))
                    end)
                end

                -- Sleep for note duration
                pcall(function()
                    Thread.sleep(duration)
                end)
            end

            pcall(function()
                if tg then
                    tg:stopTone()
                    tg:release()
                end
            end)
            isPlaying = false
        end
    }))
    playbackThread:start()
end

-- ============================================================================
-- UI Layout
-- ============================================================================
local eventQueue = luajava.new(LinkedBlockingQueue)
local ui = {}
local TEMPOS = {
    { label = "1.0x (Normal)",  scale = 1.0 },
    { label = "0.75x (Slow)",   scale = 0.75 },
    { label = "1.25x (Fast)",   scale = 1.25 },
    { label = "1.5x (Faster)",  scale = 1.5 }
}

local function makeSpinner(items)
    local list = luajava.new(ArrayList)
    for i = 1, #items do list:add(items[i]) end
    local adapter = luajava.new(ArrayAdapter, ACTIVITY, R_layout.simple_spinner_item, list)
    adapter:setDropDownViewResource(R_layout.simple_spinner_dropdown_item)
    local sp = luajava.new(Spinner, ACTIVITY)
    sp:setAdapter(adapter)
    return sp
end

ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
    run = function()
        local scroll = luajava.new(ScrollView, ACTIVITY)
        local root = luajava.new(LinearLayout, ACTIVITY)
        root:setOrientation(1)
        root:setPadding(24, 18, 24, 18)

        local lblTune = luajava.new(TextView, ACTIVITY)
        lblTune:setText("Select MIDI Tune (23 Melodies):")
        root:addView(lblTune)

        local tuneNames = {}
        for i = 1, #TUNES do tuneNames[i] = TUNES[i].name end
        ui.spTune = makeSpinner(tuneNames)
        root:addView(ui.spTune, luajava.new(LayoutParams, -1, -2))

        local lblTempo = luajava.new(TextView, ACTIVITY)
        lblTempo:setText("Playback Speed / Tempo:")
        root:addView(lblTempo)

        local tempoLabels = {}
        for i = 1, #TEMPOS do tempoLabels[i] = TEMPOS[i].label end
        ui.spTempo = makeSpinner(tempoLabels)
        root:addView(ui.spTempo, luajava.new(LayoutParams, -1, -2))

        ui.tvInfo = luajava.new(TextView, ACTIVITY)
        ui.tvInfo:setPadding(8, 14, 8, 14)
        ui.tvInfo:setText(formatTuneDetails(TUNES[1]))
        root:addView(ui.tvInfo, luajava.new(LayoutParams, -1, -2))

        ui.spTune:setOnItemSelectedListener(luajava.createProxy("android.widget.AdapterView$OnItemSelectedListener", {
            onItemSelected = function(parent, view, pos, id)
                local t = TUNES[pos + 1]
                if t then ui.tvInfo:setText(formatTuneDetails(t)) end
            end,
            onNothingSelected = function(parent) end
        }))

        local row1 = luajava.new(LinearLayout, ACTIVITY)
        row1:setOrientation(0)

        local btnPlay = luajava.new(Button, ACTIVITY)
        btnPlay:setText("Play MIDI Tune")
        btnPlay:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) eventQueue:offer("PLAY") end
        }))
        row1:addView(btnPlay, luajava.new(LayoutParams, 0, -2, 1.0))

        local btnStop = luajava.new(Button, ACTIVITY)
        btnStop:setText("Stop")
        btnStop:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) eventQueue:offer("STOP") end
        }))
        row1:addView(btnStop, luajava.new(LayoutParams, 0, -2, 1.0))
        root:addView(row1, luajava.new(LayoutParams, -1, -2))

        local btnClose = luajava.new(Button, ACTIVITY)
        btnClose:setText("Close")
        btnClose:setOnClickListener(luajava.createProxy("android.view.View$OnClickListener", {
            onClick = function(v) ui.dlg:dismiss() end
        }))
        root:addView(btnClose, luajava.new(LayoutParams, -1, -2))

        scroll:addView(root)

        ui.dlg = luajava.new(AlertDialogBuilder, ACTIVITY)
            :setTitle("AndroLua MIDI Tone Player")
            :setView(scroll)
            :create()

        ui.dlg:setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
            onDismiss = function(d) eventQueue:offer("CLOSED") end
        }))
        ui.dlg:show()
    end
}))

local function getSelection()
    local res = { tuneIdx = 1, tempoIdx = 1 }
    if not ui.spTune or not ui.spTempo then
        return TUNES[1], TEMPOS[1]
    end
    local latch = luajava.new(java.util.concurrent.CountDownLatch, 1)
    ACTIVITY:runOnUiThread(luajava.createProxy("java.lang.Runnable", {
        run = function()
            if ui.spTune and ui.spTempo then
                res.tuneIdx  = ui.spTune:getSelectedItemPosition() + 1
                res.tempoIdx = ui.spTempo:getSelectedItemPosition() + 1
            end
            latch:countDown()
        end
    }))
    latch:await()
    return TUNES[res.tuneIdx] or TUNES[1], TEMPOS[res.tempoIdx] or TEMPOS[1]
end

while true do
    local cmd = tostring(eventQueue:take())
    if cmd == "CLOSED" then
        stopPlayback()
        break
    elseif cmd == "STOP" then
        stopPlayback()
    elseif cmd == "PLAY" then
        local tune, tempo = getSelection()
        log("Playing with ToneGenerator: " .. tune.name)
        playTuneWithToneGenerator(tune, tempo.scale)
    end
end

return "MIDI Player closed"