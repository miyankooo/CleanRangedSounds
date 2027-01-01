local addonName, ns = ...

-- The pages under Options > AddOns, as Blizzard's own settings lists: the main page picks which shots your weapons play,
-- and a page per weapon mutes its sounds.
local categoryIDs = {}

-- Settings.CreateCheckbox and its siblings insert the row from addon code, which taints the game's settings search.
local function AddHeader(category, title)
  Settings.RegisterInitializer(category, CreateSettingsListSectionHeaderInitializer(title))
end

-- One file of a group: ticked, it plays, and Play sounds it once, also while it is unticked. The row is Blizzard's
-- checkbox with a button, built without CreateSettingsCheckboxWithButtonInitializer, whose search tag for the button
-- would be written by addon code and taint the search too.
local function AddSoundRow(category, group, index, file)
  local setting = Settings.RegisterProxySetting(category, addonName .. "_" .. file, Settings.VarType.Boolean,
    ns.FileLabel(group, index), not group.mutedByDefault, function() return not ns.db.muted[file] end,
    function(ticked)
      ns.db.muted[file] = not ticked
      ns.Refresh(group)
    end)
  local data = Settings.CreateSettingInitializerData(setting, nil, group.tooltip)
  data.buttonText = "Play"
  data.OnButtonClick = function() ns.PlayFile(file) end
  Settings.RegisterInitializer(category,
    Settings.CreateSettingInitializer("SettingsCheckboxWithButtonControlTemplate", data))
end

-- Which shot sounds your own shots with a weapon pick from. Replacing mutes the game's whole shot group, since its own
-- pick cannot be read (Core/Sounds.lua Replacing), so it silences every weapon the game plays that group for.
local function AddPlaysRow(category, weapon, sound)
  local silenced = {}
  for _, other in ipairs(ns.weapons) do
    if other.gameShots == weapon.gameShots then silenced[#silenced + 1] = other.key .. "s" end
  end
  local tooltip = ("Your own %s shots play the %s shots you ticked. Tick several to mix them. While your pick differs"
    .. " from the game's own, other players' %s fire silently."):format(weapon.key, sound.key,
    table.concat(silenced, " and "))

  local plays = ns.db.plays[weapon.key]
  local setting = Settings.RegisterProxySetting(category, ("%s_%s_plays_%s"):format(addonName, weapon.key, sound.key),
    Settings.VarType.Boolean, sound.label .. " Shots", sound.key == weapon.gameShots,
    function() return plays[sound.key] end,
    function(ticked)
      plays[sound.key] = ticked
      ns.Refresh(ns.shotGroups[weapon.gameShots])
    end)
  Settings.RegisterInitializer(category, Settings.CreateCheckboxInitializer(setting, nil, tooltip))
end

-- Waits for login, since callbacks of one event run in no fixed order and ADDON_LOADED loads the saved settings.
EventUtil.ContinueOnPlayerLogin(function()
  local main = Settings.RegisterVerticalLayoutCategory(ns.title)
  categoryIDs.main = main:GetID()
  for _, weapon in ipairs(ns.weapons) do
    AddHeader(main, ("Your %s Shots Play"):format(weapon.label))
    for _, sound in ipairs(ns.weapons) do AddPlaysRow(main, weapon, sound) end

    local page = Settings.RegisterVerticalLayoutSubcategory(main, weapon.label)
    categoryIDs[weapon.key] = page:GetID()
    for _, group in ipairs(ns.groups) do
      if group.weapon == weapon.key then
        AddHeader(page, group.label)
        for index, file in ipairs(group.files) do AddSoundRow(page, group, index, file) end
      end
    end
  end
  Settings.RegisterAddOnCategory(main)
end)

-- Opens on the page of the weapon you have equipped. In combat it waits for the end, since the settings panel's open
-- path has restrictions.
local waitingForCombat = false
function ns.OpenSettings()
  if InCombatLockdown() then
    ns.Print("Opens after combat.")
    if not waitingForCombat then
      waitingForCombat = true
      EventUtil.RegisterOnceFrameEventAndCallback("PLAYER_REGEN_ENABLED", function()
        waitingForCombat = false
        ns.OpenSettings()
      end)
    end
    return
  end
  Settings.OpenToCategory(categoryIDs[ns.EquippedWeapon() or "main"])
end

-- One long command and one short alias. The bare command opens the settings; help and intro are the shared words,
-- and any other word prints the hint.
SLASH_CLEANRANGEDSOUNDS1, SLASH_CLEANRANGEDSOUNDS2 = "/cleanrangedsounds", "/crs"
SlashCmdList.CLEANRANGEDSOUNDS = function(message)
  local command = strtrim(message or ""):lower()
  if command == "" then
    ns.OpenSettings()
  elseif command == "help" or command == "?" then
    ns.Print("Type /crs for the settings, /crs intro to see the welcome line again, or /crs help for this list.")
  elseif command == "intro" then
    ns.PrintWelcome()
  else
    ns.Print("Unknown command. Type /crs help for the list.")
  end
end

-- Addon Compartment entry points named in the toc. Blizzard calls them with the addon name first, then the menu row.
function CleanRangedSounds_CompartmentClick()
  ns.OpenSettings()
end

-- The tooltip lists how many sounds each weapon has muted, then what a click does.
function CleanRangedSounds_CompartmentEnter(_, menuButton)
  GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
  GameTooltip_SetTitle(GameTooltip, ns.title)
  for _, weapon in ipairs(ns.weapons) do
    local muted, total = 0, 0
    for _, group in ipairs(ns.groups) do
      if group.weapon == weapon.key then
        for _, file in ipairs(group.files) do
          total = total + 1
          if ns.db.muted[file] then muted = muted + 1 end
        end
      end
    end
    GameTooltip_AddColoredDoubleLine(GameTooltip, weapon.label, ("%d of %d muted"):format(muted, total),
      HIGHLIGHT_FONT_COLOR, HIGHLIGHT_FONT_COLOR)
  end
  GameTooltip_AddInstructionLine(GameTooltip, "Click to open the settings.")
  GameTooltip:Show()
end

function CleanRangedSounds_CompartmentLeave()
  GameTooltip:Hide()
end
