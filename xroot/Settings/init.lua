local Variable = require "Settings.Variable"
local Env = require "Env"
local Timer = require "Timer"

local settingsFile = app.roots.rear .. "/settings.lua"
local variables = nil
local promiseToSave = nil

local defaults = {
  sampleRate = {
    category = "General",
    description = "Sample Rate:",
    value = "48kHz",
    choices = {
      "48kHz",
      "96kHz"
    }
  },
  frameLength = {
    category = "General",
    description = "Frame Size:",
    value = "128",
    choices = {
      "32",
      "64",
      "128"
    }
  },
  animation = {
    category = "General",
    description = "Set the GUI animation speed or disable it.",
    value = "normal",
    choices = {
      "slow",
      "normal",
      "fast",
      "disabled"
    }
  },
  screenSaver = {
    category = "Screen Saver",
    description = "Starts when inactive for:",
    value = "30 mins",
    choices = {
      "1 min",
      "2 mins",
      "5 mins",
      "10 mins",
      "30 mins",
      "2 hours",
      "1 day"
    },
    onSet = function(value)
      if value == "1 min" then
        app.UIThread.setScreenSaverTime(1 * 60)
      elseif value == "2 mins" then
        app.UIThread.setScreenSaverTime(2 * 60)
      elseif value == "5 mins" then
        app.UIThread.setScreenSaverTime(5 * 60)
      elseif value == "10 mins" then
        app.UIThread.setScreenSaverTime(10 * 60)
      elseif value == "30 mins" then
        app.UIThread.setScreenSaverTime(30 * 60)
      elseif value == "2 hours" then
        app.UIThread.setScreenSaverTime(2 * 3600)
      elseif value == "1 day" then
        app.UIThread.setScreenSaverTime(24 * 3600)
      end
    end
  },
  screenSaverGraphics = {
    category = "Screen Saver",
    description = "Choice of graphics:",
    value = "bubbles",
    choices = {
      "blank",
      "2lines",
      "grid",
      "bubbles",
      "maze",
      "forest",
      "snow",
      "rain",
      "perlin",
      "voronoi",
      "cycle"
    },
    onSet = function(value)
      if value == "cycle" then
        app.UIThread.setCycleMode(true)
        app.UIThread.setScreenSaver("bubbles")
      else
        app.UIThread.setCycleMode(false)
        app.UIThread.setScreenSaver(value)
      end
    end
  },
  outputScale = {
    category = "General",
    description = "Output level scale:",
    value = "100%",
    choices = {
      "100%",
      "75%",
      "50%",
      "25%",
      "10%"
    },
    onSet = function(value)
      local scales = {
        ["100%"] = 1.0,
        ["75%"] = 0.75,
        ["50%"] = 0.5,
        ["25%"] = 0.25,
        ["10%"] = 0.1
      }
      app.UIThread.setOutputScale(scales[value] or 1.0)
    end
  },
  enableDevMode = {
    category = "General",
    description = "Enable development mode? (requires reboot)",
    value = false,
    onSet = function(value)
      if value and app.TESTING then
        app.enableDevMode()
      else
        app.disableDevMode()
      end
    end
  },
  -- [stol:infra-crash-diag-debug-mode-ui] Arms the crash-diagnostics facility
  -- (sibling to enableDevMode). On hardware the sibling's exception-hook capture
  -- keys off this flag; on the emu it gates the flight recorder + injector. The
  -- onSet arms/disarms the C flight-recorder ring so recording is zero-cost when
  -- this is off.
  enableCrashDiagnostics = {
    category = "General",
    description = "Enable crash diagnostics? (arms immediately)",
    value = false,
    onSet = function(value)
      app.flightRecorderArm(value and true or false)
    end
  },
  -- [stol:crashdiag-ui-heartbeat] Separate opt-in for UI/main-thread hang detection
  -- (option c). OFF by default: a legit long main-thread op (preset load, package
  -- install, graph recompile) can trip it, so it is enabled only while actively
  -- hunting a suspected UI/constructor hang. Requires crash diagnostics to also be
  -- on (the monitor Clock runs only then).
  enableUiHangDetection = {
    category = "General",
    description = "Detect UI-thread hangs? (advanced; may reboot on long ops)",
    value = false,
    onSet = function(value)
      app.uiHangArm(value and true or false)
    end
  },
  unitControlReadoutSource = {
    category = "Units",
    description = "Displayed value for unit control readouts.",
    value = "bias",
    choices = {
      "bias",
      "actual"
    }
  },
  unitDisableOnBypass = {
    category = "Units",
    description = "Does bypassing a unit also disable it?",
    value = "no",
    choices = {
      "yes",
      "no"
    }
  },
  unitBrowserDefault = {
    category = "Units",
    description = "Default unit browsing mode:",
    value = "last",
    choices = {
      "last",
      "category",
      "A-to-Z",
      "presets"
    }
  },
  -- [stol:control-shift-subdisplay-indicator] Persistent mark on controls that
  -- swap their sub display under SHIFT. OFF by default to match how the fork
  -- currently ships: the affordance has always been invisible, so turning it on
  -- for everyone would silently change every unit's appearance on update.
  -- Detection is structural (see ViewControl:hasShiftLayer), so no unit or
  -- package has to declare anything and third-party packages are covered too.
  showShiftLayerHints = {
    category = "Units",
    -- Starts with "Show" both to match the sibling rows ("Show favorites in unit
    -- browser?", "Show section dividers in dense picker?") and because a leading
    -- "M" renders a pixel left of every other row: consolas10 gives M xoffset=0
    -- while N/S/U/D get xoffset=1, so an M-initial description breaks the visual
    -- left edge of the settings list.
    description = "Show SHIFT sub-display marks?",
    value = false,
    onSet = function()
      local Signal = require "Signal"
      Signal.emit("onShiftLayerHintsChanged")
    end
  },
  containerUnitNameGen = {
    category = "Units",
    description = "Name generation for container units:",
    value = "poet",
    choices = {
      "poet",
      "robot",
      "off"
    }
  },
  showFavorites = {
    category = "Unit Picker",
    description = "Show favorites in unit browser?",
    value = true
  },
  pickerStyle = {
    category = "Unit Picker",
    description = "Unit picker style:",
    value = "dense",
    choices = {
      "dense",
      "original"
    }
  },
  pickerSectionDividers = {
    category = "Unit Picker",
    description = "Show section dividers in dense picker?",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  pickerDefaultSort = {
    category = "Unit Picker",
    description = "Dense picker default sort:",
    value = "recents",
    choices = {
      "recents",
      "alpha",
      "type",
      "package",
      "keyword",
      "favs"
    }
  },
  pickerPinFavorites = {
    category = "Unit Picker",
    description = "Pin favorites to top of dense picker?",
    value = "no",
    choices = {
      "yes",
      "no"
    }
  },
  pickerPinRecents = {
    category = "Unit Picker",
    description = "Pin recents to top of dense picker?",
    value = "no",
    choices = {
      "yes",
      "no"
    }
  },
  sceneMode = {
    category = "Scenes",
    description = "Scene mode (replaces hold mode):",
    value = "on",
    choices = {
      "off",
      "on"
    }
  },
  sequencerClockSource = {
    category = "Sequencer",
    description = "Clock source:",
    value = "internal",
    choices = {
      "internal",
      "external"
    },
    onSet = function()
      local seqTask = app.AudioThread.getSequencerTask()
      if not seqTask then return end
      local Settings = require "Settings"
      local v = Settings.get("sequencerClockSource")
      if v == "external" then
        seqTask:setClockSource(1)  -- CLOCK_EXTERNAL
      else
        seqTask:setClockSource(0)  -- CLOCK_INTERNAL
      end
    end
  },
  fileRecorderChannelCount = {
    category = "Multitrack Recorder",
    description = "Channel Count:",
    value = "6",
    choices = {
      "6",
      "8",
      "10",
      "12"
    },
    onSet = function()
      local FileRecorder = require "FileRecorder"
      FileRecorder:onChannelCountChanged()
    end
  },
  fileRecorderSingleTrackSaving = {
    category = "Multitrack Recorder",
    description = "Save single tracks to file or folder?",
    value = "file",
    choices = {
      "file",
      "folder"
    }
  },
  restoreLastSlotAction = {
    category = "Quicksave",
    description = "Restore last quicksave on boot?",
    value = "prompt",
    choices = {
      "yes",
      "no",
      "prompt"
    }
  },
  quickSaveRestoresClipboard = {
    category = "QuickSave",
    description = "Restore the clipboard contents?",
    value = "no",
    choices = {
      "yes",
      "no"
    }
  },
  quickSaveRestoresRecorder = {
    category = "QuickSave",
    description = "Restore the recorder configuration?",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  insertSliceAtZeroCrossing = {
    category = "Sample Player",
    description = "INS: slices at nearest zero crossing?",
    value = true
  },
  shiftInsertSliceAtZeroCrossing = {
    category = "Sample Player",
    description = "Shift+INS: slices at nearest zero crossing?",
    value = false
  },
  confirmChainClear = {
    category = "Confirmations",
    description = "When clearing a chain...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmUnitDelete = {
    category = "Confirmations",
    description = "When deleting a unit...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmGlobalChainDelete = {
    category = "Confirmations",
    description = "When deleting a global chain...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmPurgeUnusedSamples = {
    category = "Confirmations",
    description = "When purging unused samples...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmClearSlices = {
    category = "Confirmations",
    description = "When clearing all slices...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmSampleEdit = {
    category = "Confirmations",
    description = "When editing a sample...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmClearFavorites = {
    category = "Confirmations",
    description = "When clearing all favorites...",
    value = true
  },
  confirmSceneDelete = {
    category = "Confirmations",
    description = "When deleting a scene...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmSceneModeReset = {
    category = "Confirmations",
    description = "When resetting scene mode...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  confirmQuickSaveOverwrite = {
    category = "Confirmations",
    description = "When saving over an occupied quicksave...",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  textInputMethod = {
    category = "Interface",
    description = "Text input method:",
    value = "grid",
    choices = {
      "grid",
      "slot"
    }
  },
  samplePreviewStop = {
    category = "File Browser",
    description = "Stop sample preview when focus changes?",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  usbEnable = {
    category = "USB",
    description = "USB enabled?",
    value = "no",
    choices = {
      "yes",
      "no"
    },
    onSet = function()
      local Signal = require "Signal"
      Signal.emit("onUSBEnableChanged")
    end
  },
  usbMode = {
    category = "USB",
    description = "USB Device Mode",
    value = "card",
    choices = {
      "card",
      "serial"
    },
    onSet = function()
      local Signal = require "Signal"
      Signal.emit("onUSBModeChanged")
    end
  },
  floatingMenuDelay = {
    category = "General",
    description = "Long press time for floating menu:",
    value = "0.3s",
    choices = {
      "0.2s",
      "0.3s",
      "0.5s"
    }
  },
  bpm = {
    -- Hidden from the System Settings UI (see Settings/Interface.lua)
    -- since BPM is set inside the sequencer takeover via shift+S2
    -- latch + encoder. The entry still exists in defaults so the
    -- saved BPM persists across reboot via the standard Settings
    -- load path -- onSet pushes it into the engine on boot.
    category = "Sequencer",
    description = "Global BPM:",
    value = "120",
    onSet = function(value)
      local n = tonumber(value)
      if n then
        app.AudioThread.getSequencerTask():setBpm(n)
      end
    end
  },
  unifyConfirm = {
    category = "Sequencer",
    description = "Confirm before mark-modal Unify?",
    value = "yes",
    choices = {
      "yes",
      "no"
    }
  },
  quickSaveRestoresSequencerTransport = {
    -- Default "no" preserves the locked decision that quicksave load
    -- force-stops all slots (so the user always lands in a quiet
    -- predictable state). "yes" opts into resuming whichever slots
    -- were saved running -- consult Persist.lua's deserialize path.
    category = "Sequencer",
    description = "QuickSave restores transport state?",
    value = "no",
    choices = {
      "yes",
      "no"
    }
  }
}

--------------------------------------------------------

local function get(name)
  local var = variables[name]
  return var and var.value
end

local function loadDefaults()
  variables = {}
  for name, data in pairs(defaults) do
    if type(data.value) == "boolean" then
      variables[name] = Variable.Boolean(name, data.category, data.description,
                                         data.value, data.onSet)
    elseif type(data.value) == "string" then
      variables[name] = Variable.String(name, data.category, data.description,
                                        data.value, data.choices, data.onSet)
    elseif type(data.value) == "number" then
      variables[name] = Variable.Number(name, data.category, data.description,
                                        data.value, data.min, data.max,
                                        data.onSet)
    end
  end
end

local function cancelScheduledSave()
  if promiseToSave then
    Timer.cancel(promiseToSave)
    promiseToSave = nil
  end
end

local function syncFirmwareConfig(allowReboot)
  -- Make sure the firmware.cfg matches with settings.
  local sampleRate = 1000 * tonumber(get("sampleRate"):sub(1, 2))
  local frameLength = tonumber(get("frameLength"))
  if app.globalConfig.sampleRate ~= sampleRate or app.globalConfig.frameLength ~=
      frameLength then
    if allowReboot then
      app.Config_store(sampleRate, frameLength)
      local Verification = require "Verification"
      local dialog = Verification.Main("These changes require a restart.",
                                       "Restart now?")
      local task = function(ans)
        if ans then
          local Application = require "Application"
          Application.restart(true)
        end
      end
      dialog:subscribe("done", task)
      dialog:show()
    else
      app.logInfo("Updating settings to match firmware configuration.")
      variables["sampleRate"]:set(tostring(sampleRate) .. "kHz")
      variables["frameLength"]:set(tostring(frameLength))
    end
  end
end

local function save()
  local Persist = require "Persist"
  local Overlay = require "Overlay"
  local Busy = require "Busy"
  Busy.start("Saving settings to rear card...")
  app.logInfo("Saving settings to %s.", settingsFile)
  local t = {
    firmwareVersion = app.FIRMWARE_VERSION
  }
  for name, v in pairs(variables) do
    t[name] = v.value
  end
  if not Persist.writeTable(settingsFile, t) then
    Busy.stop()
    Overlay.flashMainMessage("Failed to save settings (>_<)")
    app.logError("Failed to save settings.")
  else
    Busy.stop()
    Overlay.flashMainMessage("Settings saved.")
  end
  syncFirmwareConfig(true)
end

-- A saved choice can outlive the option itself (e.g. a removed screensaver).
local function isRetiredScreenSaver(name, var, value)
  if name ~= "screenSaverGraphics" then
    return false
  end
  for _, choice in ipairs(var.choices) do
    if choice == value then
      return false
    end
  end
  return true
end

local function load()
  local Persist = require "Persist"
  local Busy = require "Busy"
  loadDefaults()
  -- overwrite defaults
  app.logInfo("Loading settings from %s.", settingsFile)
  Busy.start("Loading settings...")
  local t = Persist.readTable(settingsFile)
  if t then
    for name, var in pairs(variables) do
      local value = t[name]
      if value then
        if isRetiredScreenSaver(name, var, value) then
          -- Still go through set() so that onSet applies the default.
          value = var.value
        end
        var:set(value)
      end
    end
  else
    app.logInfo("No settings file found.")
  end
  Busy.stop()
end

local function scheduleSave()
  cancelScheduledSave()
  promiseToSave = Timer.after(5, function()
    promiseToSave = nil
    save()
  end)
end

local function saveIfNeeded()
  if promiseToSave then
    cancelScheduledSave()
    save()
  end
end

local function set(name, value)
  local var = variables[name]
  if var then
    var:set(value)
    scheduleSave()
  end
end

local function variable(name)
  return variables[name]
end

local function init()
  app.Card_mount(0)
  load()

  local screenSaver = variables["screenSaver"]
  if screenSaver and screenSaver.onSet then
    screenSaver.onSet(screenSaver.value)
  end

  local outputScale = variables["outputScale"]
  if outputScale and outputScale.onSet then
    outputScale.onSet(outputScale.value)
  end

  syncFirmwareConfig(false)
end

return {
  init = init,
  get = get,
  set = set,
  variable = variable,
  save = save,
  load = load,
  scheduleSave = scheduleSave,
  saveIfNeeded = saveIfNeeded
}
