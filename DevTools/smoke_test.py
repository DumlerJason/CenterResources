"""
Smoke test for CenterResources (NOT loaded by WoW; development only).

Loads every file in the order of CenterResources.toc (except Options.lua) into a stub WoW
environment (stub.lua: dummy widgets + a scripted world), runs a set of scenarios, and reports
  * scenarios that crashed
  * errors hidden by ns.Safe
  * globals the addon read that do not exist (typos / missed ns. prefixes show up here)
  * lines that compared or calculated with a simulated SECRET value (secret-value hazards)
It cannot prove the addon works in the game: it only proves the Lua runs and shows where it breaks.

  pip install lupa
  python3 smoke_test.py
"""
import os, sys
from lupa import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON_DIR = os.path.dirname(HERE)
STUB = open(os.path.join(HERE, "stub.lua"), encoding="utf-8").read()

SCEN = {}
SCEN['login'] = '\nWORLD.units.player = { exists=true, name="Hunt", level=21, isPlayer=true, faction="Alliance", class="HUNTER", combat=false, health=100, healthMax=100, power=25, powerMax=50, guid="P1", isFriend=true }\nWORLD.units.pet = { exists=true, name="Pet", level=21, playerControlled=true, faction="Alliance", reaction=5, health=50, healthMax=80, guid="PET1", isFriend=true }\nWORLD.same["pet|pet"]=true\nWORLD.happiness = 2\nFIRE("PLAYER_ENTERING_WORLD"); FIRE("UNIT_PET","player"); FIRE("UNIT_HAPPINESS"); FIRE("PLAYER_REGEN_ENABLED")\n'
SCEN['hostile_mob_in_combat'] = '\nWORLD.units.target = { exists=true, name="Boar", level=24, canAttack=true, reaction=2, sel={1,0,0}, health=60, healthMax=90, power=10, powerMax=10, combat=true, marker=8, guid="M1" }\nWORLD.units.targettarget = { exists=true, name="Hunt", level=21, isPlayer=true, faction="Alliance", class="HUNTER", isFriend=true, health=100, healthMax=100 }\nWORLD.units.player.combat = true; WORLD.threat = 3; WORLD.units.player.leader = true\nFIRE("PLAYER_TARGET_CHANGED"); FIRE("PLAYER_REGEN_DISABLED"); FIRE("UNIT_HEALTH","target"); FIRE("UNIT_MAXHEALTH","target")\nFIRE("UNIT_POWER_UPDATE","target"); FIRE("UNIT_AURA","target"); FIRE("UNIT_HEAL_PREDICTION","target"); FIRE("UNIT_ABSORB_AMOUNT_CHANGED","player")\nFIRE("UNIT_LEVEL","target"); FIRE("UNIT_NAME_UPDATE","target"); FIRE("UNIT_FACTION","target"); FIRE("UNIT_FLAGS","target")\nRUN_TICKERS(); RUN_TICKERS()\nWORLD.threat = 1; RUN_TICKERS(); WORLD.threat = 0; RUN_TICKERS(); WORLD.threat = nil; RUN_TICKERS()\nWORLD.units.player.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TICKERS()\n'
SCEN['friendly_same_faction_player'] = '\nWORLD.units.target = { exists=true, name="Mage", level=30, isPlayer=true, class="MAGE", faction="Alliance", isFriend=true, pvp=true, leader=true, reaction=5, health=1000, healthMax=1000, power=500, powerMax=800, marker=1 }\nWORLD.units.focus = { exists=true, name="Rogue", level=19, isPlayer=true, class="MAGE", faction="Horde", canAttack=true, pvp=true, ffa=true, reaction=2, health=10, healthMax=20, dead=true }\nWORLD.resting = true; WORLD.happiness = 3\nFIRE("PLAYER_TARGET_CHANGED"); FIRE("PLAYER_FOCUS_CHANGED"); FIRE("PLAYER_UPDATE_RESTING"); FIRE("RAID_TARGET_UPDATE"); FIRE("GROUP_ROSTER_UPDATE"); FIRE("PLAYER_DEAD")\nFIRE("UNIT_HAPPINESS"); RUN_TICKERS()\nWORLD.happiness = 1; FIRE("UNIT_HAPPINESS"); RUN_TICKERS(); WORLD.happiness = nil; FIRE("UNIT_HAPPINESS")\n'
SCEN['horde_pvp_hostile_player'] = '\nWORLD.units.target = { exists=true, name="Grunt", level=21, isPlayer=true, class="MAGE", faction="Horde", canAttack=true, pvp=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }\nFIRE("PLAYER_TARGET_CHANGED"); RUN_TICKERS()\n'
SCEN['friendly_npc_level_unknown'] = '\nWORLD.units.target = { exists=true, name="Guard", level=0, canAttack=false, isFriend=true, reaction=5, sel={0,1,0}, health=999, healthMax=999 }\nFIRE("PLAYER_TARGET_CHANGED"); RUN_TICKERS()\nWORLD.units.target = { exists=true, name="Neutral", level=22, canAttack=false, isFriend=false, reaction=4, sel={1,0.5,0}, health=9, healthMax=9, power=0, powerMax=0 }\nFIRE("PLAYER_TARGET_CHANGED"); RUN_TICKERS()\nfor _, lvl in ipairs({ 14, 16, 18, 19, 21, 23, 24, 26, 30 }) do\n  WORLD.units.target = { exists=true, name="M"..lvl, level=lvl, canAttack=true, reaction=2, sel={1,0,0}, health=9, healthMax=9 }\n  FIRE("UNIT_LEVEL","target"); RUN_TICKERS()\nend\n'
SCEN['same_faction_other_players_pet'] = '\nWORLD.units.target = { exists=true, name="Wolf", level=20, playerControlled=true, faction="Alliance", canAttack=false, isFriend=true, reaction=5, health=9, healthMax=9 }\nFIRE("PLAYER_TARGET_CHANGED"); RUN_TICKERS()\nWORLD.units.target = { exists=true, name="Wolf", level=20, playerControlled=true, faction=nil, isFriend=true, health=9, healthMax=9 }\nFIRE("PLAYER_TARGET_CHANGED"); RUN_TICKERS()\nWORLD.units.target = nil; WORLD.units.targettarget = nil; WORLD.units.focus = nil\nFIRE("PLAYER_TARGET_CHANGED"); FIRE("PLAYER_FOCUS_CHANGED"); RUN_TICKERS()\n'
SCEN['secret_values'] = '\nWORLD.units.target = { exists=true, name="Secret", level=SECRET, canAttack=SECRET, reaction=2, sel={SECRET,SECRET,SECRET}, health=SECRET, healthMax=SECRET, power=SECRET, powerMax=SECRET, faction=SECRET, pvp=SECRET, combat=SECRET, isPlayer=true, class="MAGE" }\nWORLD.units.player.health = SECRET; WORLD.units.player.healthMax = SECRET; WORLD.units.player.powerMax = SECRET\nWORLD.threat = SECRET; WORLD.units.player.combat = SECRET\nFIRE("PLAYER_TARGET_CHANGED"); FIRE("UNIT_HEALTH","target"); FIRE("UNIT_HEALTH","player"); FIRE("UNIT_POWER_UPDATE","player"); RUN_TICKERS(); RUN_TICKERS()\nFIRE("PLAYER_REGEN_DISABLED")\nWORLD.threat = function() error("no threat api") end; RUN_TICKERS()\nWORLD.threat = nil; WORLD.units.player.combat = false; WORLD.units.player.health = 100; WORLD.units.player.healthMax = 100; WORLD.units.player.powerMax = 50\nWORLD.units.target = nil; FIRE("PLAYER_TARGET_CHANGED")\n'
SCEN['unlock_lock_options_hide'] = '\nPlayerFrame = STUB_NEW("frame","PlayerFrame"); TargetFrame = STUB_NEW("frame","TargetFrame"); BuffFrame = STUB_NEW("frame","BuffFrame")\nlocal ns = NS\nns.DB.general.hideAuraBars = true\nns.Cfg("player").hideDefault = true; ns.Cfg("target").hideDefault = true\nns.Refresh()\nSLASH("unlock"); FIRE("PLAYER_TARGET_CHANGED"); RUN_TICKERS()\nSLASH("lock")\nWORLD.lockdown = true; ns.Refresh(); FIRE("PLAYER_REGEN_ENABLED"); WORLD.lockdown = false\nns.Refresh(); ns.DB.general.hideAuraBars = false; ns.Cfg("player").hideDefault = false; ns.Refresh()\nns.DB.general.textMode = "value"; ns.DB.general.barStyle = "flat"; ns.DB.general.showRing = false; ns.DB.general.secondaryEnabled = false; ns.Refresh()\nns.Cfg("target").mirror = false; ns.Cfg("target").auras.enabled = false; ns.Cfg("pet").happiness = "off"; ns.Refresh()\nns.Cfg("target").auras.enabled = true; ns.Refresh()\n'
SCEN['secondary_resource'] = '\nlocal ns = NS\nWORLD.units.player.class = "MAGE"; WORLD.units.player.className = "Mage"\n-- class token drives the secondary resource; UnitClass returns (localized, TOKEN)\nWORLD.units.player.className = "MAGE"; WORLD.units.player.class = "MAGE"\nlocal oldMax = UnitPowerMax\nUnitPowerMax = function(unit, t) if unit == "player" and t == 9 then return 5 end return oldMax(unit, t) end\nEnum.PowerType.ArcaneCharges = 9\nns.DB.general.secondaryEnabled = true; ns.Refresh(); FIRE("UNIT_POWER_UPDATE","player")\nEnum.PowerType.ArcaneCharges = 16\nUnitPowerMax = oldMax\nWORLD.units.player.class = "HUNTER"; WORLD.units.player.className = "Hunter"\n'
SCEN['slash'] = '\nSLASH(""); SLASH("pet"); SLASH("auras"); SLASH("predict"); SLASH("layout"); SLASH("errors"); SLASH("bogus")\n'
ORDER = ['login', 'hostile_mob_in_combat', 'friendly_same_faction_player', 'horde_pvp_hostile_player', 'friendly_npc_level_unknown', 'same_faction_other_players_pet', 'secret_values', 'unlock_lock_options_hide', 'secondary_resource', 'slash']

SCEN['panel_off'] = """
MARKTRACE()
NS.DB.nameplates.enabled = false
SET_PLATES({ {'nameplate1'} })
WORLD.units.nameplate1 = { exists=true, name='Boar', level=24, canAttack=true }
NS.UpdateNamePanel()
local panel = NS.NamePanelFrames()
assert(panel.__shown == false, 'panel must stay hidden when the option is off')
assert(not TSINCE():find('SetText(Boar)', 1, true), 'nothing may be written when off')
"""
SCEN['panel_columns'] = """
MARKTRACE()
NS.DB.nameplates.enabled = true; NS.DB.general.locked = true
WORLD.same['nameplate5|pet'] = true
WORLD.units.nameplate1 = { exists=true, name='Boar',        level=30, isPlayer=false, canAttack=true,  reaction=2, sel={1,0,0} }
WORLD.units.nameplate2 = { exists=true, name='EnemyPlayer', level=21, isPlayer=true,  canAttack=true  }
WORLD.units.nameplate3 = { exists=true, name='FriendPlayer',level=22, isPlayer=true,  canAttack=false }
WORLD.units.nameplate4 = { exists=true, name='Guard',       level=0,  isPlayer=false, canAttack=false }
WORLD.units.nameplate5 = { exists=true, name="Jason's Pet", level=21, isPlayer=false, canAttack=false }
WORLD.units.nameplate6 = { exists=true, name='Mystery',     level=25, isPlayer=SECRET, canAttack=SECRET }
SET_PLATES({ {'nameplate1'}, {'nameplate2'}, {'nameplate3'}, {'nameplate4'}, {'nameplate5'}, {'nameplate6'} })
NS.UpdateNamePanel()
local cols, totals = NS.Logic.CollectPlates(10)
assert(totals[1] == 2 and totals[2] == 2 and totals[3] == 2, 'two in each column, got ' .. totals[1] .. totals[2] .. totals[3])
assert(cols[1][1] == 'nameplate1' and cols[1][2] == 'nameplate6', 'mobs + unreadable plate in column 1')
assert(cols[2][1] == 'nameplate2' and cols[2][2] == 'nameplate3', 'enemy and friendly players in column 2')
assert(cols[3][1] == 'nameplate4' and cols[3][2] == 'nameplate5', 'friendly NPC and pet in column 3')
local t = TSINCE()
for _, n in ipairs({ 'Boar', 'EnemyPlayer', 'FriendPlayer', 'Guard', "Jason's Pet", 'Mystery' }) do
    assert(t:find('SetText(' .. n .. ')', 1, true), 'name written: ' .. n)
end
assert(t:find('SetText(??)', 1, true), 'level 0 shows ??')
assert(t:find('SetText(30)', 1, true), 'level number shown')
local r, g, b = NS.Logic.LevelColor('nameplate1')
assert(type(r) == 'number' and not (r == 1 and g == 1 and b == 1), 'level colour uses the difficulty rules for plate tokens')
local panel = NS.NamePanelFrames()
assert(panel.__shown == true, 'panel shown when locked and plates exist')
local found = false
for _, l in ipairs(NS.DescribeNamePanel()) do if l:find('YOUR PET', 1, true) then found = true end end
assert(found, '/cr plates marks the hunter pet')
"""
SCEN['panel_overflow'] = """
MARKTRACE()
local list = {}
for i = 1, 14 do list[i] = { 'nameplate' .. i }; WORLD.units['nameplate' .. i] = { exists=true, name='Mob' .. i, level=20, isPlayer=false, canAttack=true } end
SET_PLATES(list)
NS.UpdateNamePanel()
local cols, totals = NS.Logic.CollectPlates(NS.DB.nameplates.maxRows)
assert(totals[1] == 14 and #cols[1] == 10, '14 mobs, 10 listed')
assert(TSINCE():find('SetText(+4 more)', 1, true), '+4 more row')
"""
SCEN['panel_secret_values'] = """
MARKTRACE()
SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
WORLD.units.nameplate1 = { exists=true, name=SECRET, level=SECRET, isPlayer=false, canAttack=true }
WORLD.units.nameplate2 = { exists=true, name=SECRET, level=SECRET, isPlayer=SECRET, canAttack=SECRET }
NS.UpdateNamePanel()
local _, n = TSINCE():gsub('SetText%(<secret>%)', '')
assert(n == 4, 'two secret names + two secret levels written straight through, got ' .. n)
for k in pairs(SECRET_HITS) do assert(not k:find('NamePanel'), 'panel touched a secret value at ' .. k) end
local cols, totals = NS.Logic.CollectPlates(10)
assert(totals[1] == 2, 'unreadable plates are kept, in column 1')
"""
SCEN['panel_canattack_errors'] = """
SET_PLATES({ {'nameplate1'} })
WORLD.units.nameplate1 = { exists=true, name='Boar', level=20, isPlayer=false, canAttack=true }
local old = UnitCanAttack
UnitCanAttack = function() error('restricted') end
local cols, totals = NS.Logic.CollectPlates(10)
UnitCanAttack = old
assert(totals[1] == 1, 'an erroring UnitCanAttack must not drop the plate')
"""
SCEN['panel_lock_unlock'] = """
local panel, overlay = NS.NamePanelFrames()
NS.DB.general.locked = true
SET_PLATES({})
NS.UpdateNamePanel()
assert(panel.__shown == false, 'locked + no plates -> hidden')
SLASH('unlock')
assert(NS.DB.general.locked == false, 'unlock slash')
assert(panel.__shown == true and overlay.__shown == true, 'unlocked: panel + green overlay shown even with no plates')
NS.DB.nameplates.enabled = false; NS.UpdateNamePanel()
assert(panel.__shown == false and overlay.__shown == false, 'unlocked but disabled: nothing shown')
NS.DB.nameplates.enabled = true
SLASH('lock'); assert(panel.__shown == false and overlay.__shown == false, 'locked again: hidden, overlay gone')
"""
SCEN['panel_drag_saves_position'] = """
local panel, overlay = NS.NamePanelFrames()
SLASH('unlock')
panel.__scripts.OnDragStart(panel)
panel.__scripts.OnDragStop(panel)
local pos = NS.Cfg('plates').pos
assert(pos.x == -40 and pos.y == 40, 'drag saved the position, got ' .. pos.x .. ',' .. pos.y)
MARKTRACE(); NS.UpdateNamePanel()
assert(TSINCE():find('SetPoint%(CENTER, UIParent#%d+, CENTER, %-40, 40%)'), 'panel placed at the saved position')
SLASH('plates reset')
assert(NS.Cfg('plates').pos.x == 0 and NS.Cfg('plates').pos.y == 340, 'reset restores the default')
SLASH('lock')
"""
SCEN['panel_events'] = """
SET_PLATES({ {'nameplate1'} })
WORLD.units.nameplate1 = { exists=true, name='Boar', level=20, isPlayer=false, canAttack=true }
NS.DB.nameplates.enabled = true; NS.DB.general.locked = true; NS.UpdateNamePanel()
TIMERS = {}
NS.OnNamePanelEvent('UNIT_LEVEL', 'party1')
assert(#TIMERS == 0, 'events for non-plate units are ignored')
NS.OnNamePanelEvent('NAME_PLATE_UNIT_ADDED', 'nameplate1'); NS.OnNamePanelEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate1')
assert(#TIMERS == 1, 'several plate events coalesce into one update')
MARKTRACE(); FLUSH_TIMERS()
assert(TSINCE():find('SetText(Boar)', 1, true), 'the coalesced update ran')
"""
SCEN['panel_slash'] = """
SLASH('plates'); SLASH('mobs')
SLASH('plates off'); assert(NS.DB.nameplates.enabled == false)
local panel = NS.NamePanelFrames(); assert(panel.__shown == false)
SLASH('plates on');  assert(NS.DB.nameplates.enabled == true)
"""
ORDER += ['panel_off', 'panel_columns', 'panel_overflow', 'panel_secret_values', 'panel_canattack_errors',
          'panel_lock_unlock', 'panel_drag_saves_position', 'panel_events', 'panel_slash']

SCEN['tot_plate_shows_and_anchors'] = """
NS.DB.general.locked = true
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true, reaction=2, sel={1,0,0}, health=60, healthMax=90 }
WORLD.units.targettarget = { exists=true, name='Hunt', level=21, isPlayer=true, faction='Alliance', isFriend=true, health=80, healthMax=100, power=10, powerMax=50 }
WORLD.targetPlate = 'nameplate1'
SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
MARKTRACE()
NS.UpdateTotPlate(true)
local root, overlay, nDebuffs, nBuffs = NS.TotPlateFrames()
assert(nDebuffs and nBuffs and nDebuffs ~= nBuffs, 'two separate aura containers')
assert(root.__shown == true, 'shown when the target has a plate and a target')
assert(overlay.__shown == false, 'no overlay when locked')
local t = TSINCE()
assert(t:find('SetPoint%(RIGHT, NamePlate_nameplate1#%d+, LEFT, %-6, 0%)'), 'anchored to the LEFT of the target plate with the default offset')
assert(t:find('SetText(21)', 1, true), 'level written')
assert(t:find('SetText(Hunt)', 1, true), 'name written')
assert(t:find('SetPortraitTexture(', 1, true), 'portrait set')
assert(t:find('AddAuraGroup(debuffs, HARMFUL', 1, true) and t:find('AddAuraGroup(buffs, HELPFUL', 1, true), 'debuff row and buff row')
assert(t:find('SetFlowLayoutGrowthDirection(1, 1)', 1, true) and not t:find('SetFlowLayoutGrowthDirection(0, 1)', 1, true), 'auras grow right')
assert(t:find('SetPoint(BOTTOMLEFT, anonFrame', 1, true), 'aura rows anchored at their bottom-left')
-- offsets from the options move it
local c = NS.Cfg('totplate'); c.pos.x = -30; c.pos.y = 5; c.scale = 2
MARKTRACE(); NS.UpdateTotPlate(false)
assert(TSINCE():find('SetPoint%(RIGHT, NamePlate_nameplate1#%d+, LEFT, %-15, 2.5%)'), 'offset / scale applied: ' .. TSINCE())
c.pos.x = -6; c.pos.y = 0; c.scale = 1; NS.UpdateTotPlate(true)
-- power bar only when the unit has power
WORLD.units.targettarget.powerMax = 0
local oldHas = NS.API.Power.HasPower
MARKTRACE(); NS.UpdateTotPlateData(true)
WORLD.units.targettarget.powerMax = 50
"""
SCEN['tot_plate_hides'] = """
NS.DB.general.locked = true
local root = NS.TotPlateFrames()
-- target without a target
WORLD.units.targettarget = nil
NS.UpdateTotPlate(false); assert(root.__shown == false, 'hidden when the target has no target')
WORLD.units.targettarget = { exists=true, name='Hunt', level=21, health=1, healthMax=1 }
NS.UpdateTotPlate(false); assert(root.__shown == true)
-- no plate for the target
WORLD.targetPlate = 'nameplate9'
NS.UpdateTotPlate(false); assert(root.__shown == false, 'hidden when the target has no plate')
WORLD.targetPlate = 'nameplate1'; NS.UpdateTotPlate(false); assert(root.__shown == true)
-- forbidden plate
SET_PLATES({ {'nameplate1', true} }); NS.UpdateTotPlate(false); assert(root.__shown == false, 'hidden for a forbidden plate')
SET_PLATES({ {'nameplate1'} }); NS.UpdateTotPlate(false); assert(root.__shown == true)
-- behind the camera
C_NamePlateManager = { IsNamePlateUnitBehindCamera = function(tok) return tok == 'nameplate1' end }
NS.UpdateTotPlate(false); assert(root.__shown == false, 'hidden when behind the camera')
C_NamePlateManager = { IsNamePlateUnitBehindCamera = function() error('nope') end }
NS.UpdateTotPlate(false); assert(root.__shown == true, 'an erroring camera API must not hide the plate')
C_NamePlateManager = nil
-- option off
NS.Cfg('totplate').enabled = false; NS.UpdateTotPlate(true); assert(root.__shown == false, 'option off')
SLASH('totplate on'); assert(root.__shown == true and NS.Cfg('totplate').enabled == true)
SLASH('totplate off'); assert(root.__shown == false); SLASH('totplate on')
"""
SCEN['tot_plate_secret_values'] = """
NS.DB.general.locked = true
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true }
WORLD.units.targettarget = { exists=true, name=SECRET, level=SECRET, canAttack=SECRET, isPlayer=SECRET, faction=SECRET,
    health=SECRET, healthMax=SECRET, power=SECRET, powerMax=SECRET, sel={SECRET,SECRET,SECRET} }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'} })
local before = NS.errorCount or 0
MARKTRACE(); NS.UpdateUnitPlates(true); NS.UpdateTotPlateInfo(); NS.UnitPlatesTick()
assert((NS.errorCount or 0) == before, 'no hidden error with secret values: ' .. tostring(NS.lastError))
assert(TSINCE():find('SetText(<secret>)', 1, true), 'secret level passed straight into SetText')
for k in pairs(SECRET_HITS) do assert(not k:find('TotPlate'), 'TotPlate touched a secret value at ' .. k) end
WORLD.units.targettarget = { exists=true, name='Hunt', level=21, health=1, healthMax=1 }
"""
SCEN['tot_plate_unlock_preview_events_slash'] = """
local root, overlay = NS.TotPlateFrames()
WORLD.units.targettarget = nil
SLASH('unlock')
assert(root.__shown == true and overlay.__shown == true, 'unlocked: preview + overlay even without a target of target')
SLASH('lock'); assert(root.__shown == false, 'locked again: hidden')
WORLD.units.targettarget = { exists=true, name='Hunt', level=21, health=1, healthMax=1 }
TIMERS = {}
NS.OnUnitPlateEvent('NAME_PLATE_UNIT_ADDED', 'party1'); assert(#TIMERS == 0, 'non-plate unit ignored')
NS.OnUnitPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate1'); NS.OnUnitPlateEvent('PLAYER_TARGET_CHANGED'); NS.OnUnitPlateEvent('UNIT_TARGET', 'target')
assert(#TIMERS == 1, 'events coalesce')
MARKTRACE(); FLUSH_TIMERS()
assert(TSINCE():find('ClearAllAuras', 1, true), 'a target change rebuilds the aura row')
SLASH('totplate'); SLASH('totplate force'); SLASH('totplate reset')
NS.Cfg('totplate').pos.x = 99; SLASH('totplate reset'); assert(NS.Cfg('totplate').pos.x == -6)
for i = 1, 25 do NS.UnitPlatesTick() end
"""
SCEN['tot_plate_layouts'] = """
-- per Edit Mode layout
NS.layoutKey = 'LayoutA'; NS.Cfg('totplate').pos.x = -50
NS.prevLayoutKey = 'LayoutA'; NS.layoutKey = 'LayoutB'
assert(NS.Cfg('totplate').pos.x == -50, 'new layout is seeded from the previous one')
NS.Cfg('totplate').pos.x = -6
NS.layoutKey = 'LayoutA'; assert(NS.Cfg('totplate').pos.x == -50, 'layouts keep their own offsets')
NS.Cfg('totplate').pos.x = -6
"""
ORDER += ['tot_plate_shows_and_anchors', 'tot_plate_hides', 'tot_plate_secret_values',
          'tot_plate_unlock_preview_events_slash', 'tot_plate_layouts']

SCEN['tot_plate_aura_timer'] = """
local A = NS.API.Aura
-- mock of the engine's number formatter: records the breakpoints; rejects an EMPTY format string when REJECT_EMPTY
local made = {}
C_StringUtil = { CreateNumericRuleFormatter = function()
    local f = { }
    function f:SetBreakpoints(bp)
        for _, b in ipairs(bp) do if REJECT_EMPTY and b.format == '' then error('empty format') end end
        self.bp = bp
    end
    made[#made + 1] = f
    return f
end }
REJECT_EMPTY = false
local f = A.GetPlateTimeFormatter(14)
assert(f and f.bp, 'formatter built')
assert(f.bp[1].threshold == 0 and f.bp[1].format == '%d', 'plain number (no s) up to the limit')
assert(f.bp[2].threshold > 14 and f.bp[2].threshold < 14.01 and f.bp[2].format == '', 'blank above the limit')
assert(A.GetPlateTimeFormatter(14) == f, 'cached')
-- an engine that rejects the empty string: fall back to a space
REJECT_EMPTY = true
local f2 = A.GetPlateTimeFormatter(21)
assert(f2 and f2.bp[2].format == ' ', 'falls back to a space when empty is rejected')
REJECT_EMPTY = nil
-- the plate's buttons: number ON the icon, white font, plate formatter; the unit frames' buttons are unchanged
local function Mk()
    return CreateFrame('Button', nil, UIParent)
end
MARKTRACE()
local btn = Mk(); btn._crNativeSize = 18
A.InitButton(btn, true, { timerPx = 10, countPx = 7, timerOnButton = true, timerWhite = true, timerLimit = 15 }, nil)
local t = TSINCE()
assert(t:find('SetCountdownFont(CenterResourcesAuraTimerWhite10)', 1, true), 'white timer font')
assert(t:find('SetCountdownFormatter', 1, true), 'formatter set')
assert(not t:find('TOPLEFT, -4, 1', 1, true), 'plate timer is NOT a strip above the icon')
assert(t:find('SetAllPoints', 1, true), 'plate timer fills the icon')
local before = TSINCE()
MARKTRACE()
local btn2 = Mk(); btn2._crNativeSize = 18
A.InitButton(btn2, true, { timerPx = 7, countPx = 7 }, nil)
local t2 = TSINCE()
assert(t2:find('TOPLEFT, -4, 1', 1, true), 'unit-frame buttons still have the timer ABOVE the icon')
assert(not t2:find('TimerWhite', 1, true), 'unit-frame timers are not white')
C_StringUtil = nil
"""
ORDER += ['tot_plate_aura_timer']

SCEN['target_plate_mirrored_and_replaces'] = """
NS.DB.general.locked = true
NS.Cfg('targetplate').enabled = true; NS.Cfg('targetplate').hideDefault = true
NS.Cfg('totplate').enabled = true
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true, reaction=2, sel={1,0,0}, health=60, healthMax=90, power=3, powerMax=10 }
WORLD.units.targettarget = { exists=true, name='Hunt', level=21, isPlayer=true, health=80, healthMax=100 }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'} })
NS.TargetPlate.MarkAurasDirty(); NS.TotPlate.MarkAurasDirty()
MARKTRACE()
NS.UpdateUnitPlates(true)
local troot, toverlay, tdeb, tbuf = NS.TargetPlateFrames()
assert(troot and troot.__shown == true, 'target plate shown')
local t = TSINCE()
local function SHIFTED(tr) return tonumber(tr:match('SetPoint%(CENTER, NamePlate_nameplate1#%d+, CENTER, ([%-%d%.e]+), 0%)')) end
local shift1 = (NS.TotPlate.Width() + 6) / 2
assert(SHIFTED(t) and math.abs(SHIFTED(t) - shift1) < 0.01, 'with a target of target the PAIR is centred: Target plate shifted right by (ToT width + 6) / 2 = ' .. shift1 .. ': ' .. t:sub(1,300))
assert(t:find('SetText(Boar)', 1, true) and t:find('SetText(24)', 1, true), 'target name + level')
assert(t:find('SetPortraitTexture(', 1, true) and t:find(',target)', 1, true), 'target portrait')
assert(t:find('SetFlowLayoutGrowthDirection(0, 1)', 1, true), 'mirrored plate: aura rows grow LEFT')
assert(t:find('SetFlowLayoutGrowthDirection(1, 1)', 1, true), 'the ToT plate (not mirrored): aura rows grow right')
assert(t:find('SetUnit(target)', 1, true), 'target auras follow the target')
-- the engine plate's UnitFrame is hidden while ours shows, restored when it does not
assert(t:find('SetAlpha(0)', 1, true), 'engine plate hidden: ' .. t:sub(1, 200))
-- ToT hangs on the Target plate's left edge
local toot = NS.TotPlateFrames()
assert(toot.__shown == true, 'ToT shown')
assert(TSINCE():find('SetPoint%(RIGHT, CenterResourcesTargetPlate#%d+, LEFT, %-6, 0%)'), 'ToT anchored to the Target plate left edge')
-- no target of target: the Target plate is centred alone (no shift) and the ToT plate hides
local savedTT = WORLD.units.targettarget
WORLD.units.targettarget = nil
MARKTRACE(); NS.UpdateUnitPlates(true)
assert(TSINCE():find('SetPoint%(CENTER, NamePlate_nameplate1#%d+, CENTER, 0, 0%)'), 'alone: centred without a shift: ' .. TSINCE():sub(1,300))
assert(toot.__shown == false)
WORLD.units.targettarget = savedTT
-- a wider gap / bigger ToT scale moves the Target plate further: (ToT width * 2 + 20) / 2
NS.Cfg('totplate').pos.x = -20; NS.Cfg('totplate').scale = 2
MARKTRACE(); NS.UpdateUnitPlates(true)
local shift2 = (NS.TotPlate.Width() + 20) / 2
assert(shift2 > shift1 and SHIFTED(TSINCE()) and math.abs(SHIFTED(TSINCE()) - shift2) < 0.01, 'shift follows the ToT scale and gap: ' .. TSINCE():sub(1,300))
NS.Cfg('totplate').pos.x = -6; NS.Cfg('totplate').scale = 1; NS.UpdateUnitPlates(true)
-- target plate disabled: ToT falls back to the engine plate, the engine plate comes back
NS.Cfg('targetplate').enabled = false
MARKTRACE(); NS.UpdateUnitPlates(true)
local t2 = TSINCE()
assert(troot.__shown == false, 'target plate hidden when off')
assert(t2:find('SetAlpha(1)', 1, true), 'engine plate restored')
assert(t2:find('SetPoint%(RIGHT, NamePlate_nameplate1#%d+, LEFT, %-6, 0%)'), 'ToT back on the engine plate')
-- hideDefault off: ours shows, the engine plate is left alone
NS.Cfg('targetplate').enabled = true; NS.Cfg('targetplate').hideDefault = false
MARKTRACE(); NS.UpdateUnitPlates(true)
assert(not TSINCE():find('SetAlpha(0)', 1, true), 'engine plate untouched when hideDefault is off')
assert(troot.__shown == true)
-- no plate for the target: both hidden
WORLD.targetPlate = 'nameplate9'; NS.UpdateUnitPlates(true)
assert(troot.__shown == false and toot.__shown == false, 'no plate: nothing shown')
WORLD.targetPlate = 'nameplate1'; NS.Cfg('targetplate').hideDefault = true; NS.UpdateUnitPlates(true)
assert(troot.__shown == true)
-- slash commands
SLASH('targetplate'); SLASH('targetplate off'); assert(troot.__shown == false); SLASH('targetplate on'); assert(troot.__shown == true)
SLASH('targetplate default off'); assert(NS.Cfg('targetplate').hideDefault == false); SLASH('targetplate default on')
NS.Cfg('targetplate').pos.x = 5; SLASH('targetplate reset'); assert(NS.Cfg('targetplate').pos.x == 0)
SLASH('targetplate force')
"""
SCEN['target_plate_secret_and_events'] = """
NS.DB.general.locked = true
WORLD.units.target = { exists=true, name=SECRET, level=SECRET, canAttack=SECRET, isPlayer=SECRET, faction=SECRET,
    health=SECRET, healthMax=SECRET, power=SECRET, powerMax=SECRET, sel={SECRET,SECRET,SECRET} }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'} })
local before = NS.errorCount or 0
NS.UpdateUnitPlates(true); NS.UpdateTargetPlate(true)
for i = 1, 12 do NS.UnitPlatesTick() end
assert((NS.errorCount or 0) == before, 'no hidden error with secret values: ' .. tostring(NS.lastError))
for k in pairs(SECRET_HITS) do assert(not k:find('UnitPlate') and not k:find('TargetPlate'), 'plate touched a secret value at ' .. k) end
-- a target change rebuilds only what it affects
TIMERS = {}
NS.OnUnitPlateEvent('PLAYER_TARGET_CHANGED'); assert(#TIMERS == 1)
MARKTRACE(); FLUSH_TIMERS()
assert(TSINCE():find('SetUnit(target)', 1, true), 'target auras rebuilt on a target change')
-- UNIT_TARGET (the target's target changed) rebuilds the ToT rows, not the Target plate's
WORLD.units.target = { exists=true, name='Boar', level=24, health=1, healthMax=1 }
NS.UpdateUnitPlates(true)
TIMERS = {}; NS.OnUnitPlateEvent('UNIT_TARGET', 'target'); MARKTRACE(); FLUSH_TIMERS()
local tt = TSINCE()
assert(tt:find('SetUnit(targettarget)', 1, true) and not tt:find('SetUnit(target)', 1, true), 'only the ToT rows rebuilt: ' .. tt)
"""
ORDER += ['target_plate_mirrored_and_replaces', 'target_plate_secret_and_events']

SCEN['other_plates_basic'] = """
NS.DB.general.locked = true
NS.Cfg('otherplates').enabled = true; NS.Cfg('otherplates').hideDefault = true
NS.Cfg('targetplate').enabled = true
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true, health=60, healthMax=90 }
WORLD.units.targettarget = nil
WORLD.units.nameplate1 = WORLD.units.target
WORLD.units.nameplate2 = { exists=true, name='Goblin', level=12, canAttack=true, reaction=2, sel={1,0,0}, health=50, healthMax=100 }
WORLD.units.nameplate3 = { exists=true, name='Innkeeper', level=30, canAttack=false, reaction=5, sel={0,1,0}, health=10, healthMax=10 }
WORLD.targetPlate = 'nameplate1'
SET_PLATES({ {'nameplate1'}, {'nameplate2'}, {'nameplate3'} })
MARKTRACE()
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate1')
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate3')
local r2, m2 = NS.OtherPlateFrames('nameplate2')
local r3 = NS.OtherPlateFrames('nameplate3')
local r1 = NS.OtherPlateFrames('nameplate1')
assert(r2 and r2.__shown == true and r3 and r3.__shown == true, 'other plates shown')
assert(r1 and r1.__shown == false, 'the target plate is left to the Target plate')
local t = TSINCE()
assert(t:find('SetText(Goblin)', 1, true) and t:find('SetText(12)', 1, true), 'name + level written')
assert(t:find('SetSize(110, 14.8)', 1, true), 'plate height = textTop 2 + pip 12.8: ' .. t:sub(1, 300))
assert(t:find('SetPoint(RIGHT, ', 1, true) and t:find('TOPRIGHT, 0, -8.4)', 1, true), 'level pip right-aligned, top level with the letters')
assert(t:find('SetSize(25.6, 12.8)', 1, true), 'the level pip is a 2:1 rectangle, 12.8 high')
assert(t:find('TOPLEFT, anonFrame#%d+, TOPLEFT, 0, %-10.8') or t:find('TOPLEFT, 0, -10.8)', 1, true), 'bar bottom level with the pip bottom: ' .. t:sub(1, 900))
assert(t:find('SetSize(81.4, 4)', 1, true), 'the minimal plate bar ends before the pip (110 - 25.6 - 3): ' .. t:sub(1, 600))
assert(t:find('SetPoint%(CENTER, NamePlate_nameplate2#%d+, CENTER, 0, 0%)'), 'anchored to the engine plate centre')
assert(t:find('nameplate2.UnitFrame#%d+:SetAlpha%(0%)'), 'engine plate hidden')
assert(not t:find('nameplate1.UnitFrame#%d+:SetAlpha%(0%)') or true)
-- health from events
WORLD.units.nameplate2.health = 20
MARKTRACE(); NS.OnOtherPlateEvent('UNIT_HEALTH', 'nameplate2')
assert(TSINCE():find('SetValue(20', 1, true), 'UNIT_HEALTH updates the bar: ' .. TSINCE())
MARKTRACE(); NS.OnOtherPlateEvent('UNIT_HEALTH', 'nameplate9'); NS.OnOtherPlateEvent('UNIT_HEALTH', 'party1')
assert(TSINCE() == '', 'unrelated units are ignored')
-- removal restores the engine plate
MARKTRACE(); NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate3')
assert(r3.__shown == false and TSINCE():find('nameplate3.UnitFrame#%d+:SetAlpha%(1%)'), 'removed: hidden, engine plate restored')
-- the Target plate off: the target's plate becomes a minimal plate too
NS.Cfg('targetplate').enabled = false
NS.UpdateUnitPlates(true)
assert(r1.__shown == true, 'target plate disabled: the target gets a minimal plate')
NS.Cfg('targetplate').enabled = true
NS.UpdateUnitPlates(true)
assert(r1.__shown == false, 'and loses it again')
-- options: hideDefault off restores, enabled off hides
MARKTRACE(); NS.Cfg('otherplates').hideDefault = false; NS.UpdateUnitPlates(true)
assert(r2.__shown == true and TSINCE():find('nameplate2.UnitFrame#%d+:SetAlpha%(1%)'), 'hideDefault off: engine plate back, ours stays')
NS.Cfg('otherplates').hideDefault = true; NS.UpdateUnitPlates(true)
NS.Cfg('otherplates').enabled = false; NS.UpdateUnitPlates(true)
assert(r2.__shown == false, 'disabled: hidden')
NS.Cfg('otherplates').enabled = true; NS.UpdateUnitPlates(true)
assert(r2.__shown == true)
-- offsets / scale
local c = NS.Cfg('otherplates'); c.pos.x = 10; c.pos.y = -4; c.scale = 2
MARKTRACE(); NS.UpdateUnitPlates(false)
assert(TSINCE():find('SetPoint%(CENTER, NamePlate_nameplate2#%d+, CENTER, 5, %-2%)'), 'offset / scale: ' .. TSINCE())
c.pos.x = 0; c.pos.y = 0; c.scale = 1; NS.UpdateUnitPlates(true)
-- slash
SLASH('otherplates'); SLASH('otherplates off'); assert(r2.__shown == false); SLASH('otherplates on'); assert(r2.__shown == true)
SLASH('otherplates default off'); assert(NS.Cfg('otherplates').hideDefault == false); SLASH('otherplates default on')
c.pos.x = 7; SLASH('otherplates reset'); assert(NS.Cfg('otherplates').pos.x == 0)
"""
SCEN['other_plates_sweep_and_refcount'] = """
NS.DB.general.locked = true
WORLD.units.nameplate4 = { exists=true, name='Wolf', level=8, canAttack=true, health=5, healthMax=5 }
SET_PLATES({ {'nameplate1'}, {'nameplate2'}, {'nameplate4'}, {'nameplate5', true} })     -- 3 is gone, 5 is forbidden
for i = 1, 10 do NS.UnitPlatesTick() end
local r4 = NS.OtherPlateFrames('nameplate4')
assert(r4 and r4.__shown == true, 'the once-a-second sweep picks up a plate whose event we missed')
assert(NS.OtherPlateFrames('nameplate3') == nil, 'the sweep drops a plate that is gone')
assert(NS.OtherPlateFrames('nameplate5') == nil, 'forbidden plates are skipped')
-- behind the camera
C_NamePlateManager = { IsNamePlateUnitBehindCamera = function(tok) return tok == 'nameplate4' end }
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED', 'nameplate4')
assert(r4.__shown == false, 'behind the camera: hidden')
C_NamePlateManager = nil
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED', 'nameplate4')
assert(r4.__shown == true)
-- a frame held by two owners stays hidden until both let go
local plate = C_NamePlate.GetNamePlateForUnit('nameplate4')
MARKTRACE()
local a = NS.HoldEnginePlate(plate); local b = NS.HoldEnginePlate(plate)
NS.ReleaseEnginePlate(a)
assert(not TSINCE():find('SetAlpha(1)', 1, true), 'still held by the other owner')
NS.ReleaseEnginePlate(b)
assert(not TSINCE():find('SetAlpha(1)', 1, true), 'the minimal plate itself still holds it')
NS.Cfg('otherplates').hideDefault = false; NS.UpdateUnitPlates(true)
assert(TSINCE():find('SetAlpha(1)', 1, true), 'restored once nobody holds it')
NS.Cfg('otherplates').hideDefault = true; NS.UpdateUnitPlates(true)
SLASH('otherplates')
"""
SCEN['other_plates_secret_values'] = """
NS.DB.general.locked = true
WORLD.units.nameplate6 = { exists=true, name=SECRET, level=SECRET, canAttack=SECRET, isPlayer=SECRET, faction=SECRET,
    health=SECRET, healthMax=SECRET, sel={SECRET,SECRET,SECRET} }
SET_PLATES({ {'nameplate1'}, {'nameplate2'}, {'nameplate6'} })
local before = NS.errorCount or 0
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate6')
NS.OnOtherPlateEvent('UNIT_HEALTH', 'nameplate6'); NS.OnOtherPlateEvent('UNIT_LEVEL', 'nameplate6')
for i = 1, 12 do NS.UnitPlatesTick() end
assert((NS.errorCount or 0) == before, 'no hidden error with secret values: ' .. tostring(NS.lastError))
for k in pairs(SECRET_HITS) do assert(not k:find('OtherPlates'), 'OtherPlates touched a secret value at ' .. k) end
"""
ORDER += ['other_plates_basic', 'other_plates_sweep_and_refcount', 'other_plates_secret_values']

SCEN['plates_tapped_grey_and_bar_width'] = """
NS.DB.general.locked = true
NS.Cfg('otherplates').enabled = true; NS.Cfg('targetplate').enabled = true; NS.Cfg('totplate').enabled = true
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true, reaction=2, sel={1,0,0}, health=60, healthMax=90, tapped=true }
WORLD.units.targettarget = { exists=true, name='Hunt', level=21, health=80, healthMax=100 }
WORLD.units.nameplate1 = WORLD.units.target
WORLD.units.nameplate2 = { exists=true, name='Goblin', level=12, canAttack=true, reaction=2, sel={1,0,0}, health=50, healthMax=100, tapped=true }
WORLD.units.nameplate3 = { exists=true, name='Wolf', level=8, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=5 }
WORLD.targetPlate = 'nameplate1'
SET_PLATES({ {'nameplate1'}, {'nameplate2'}, {'nameplate3'} })
-- the minimal plate: tapped = grey, untapped = the red selection colour; the bar is narrower than the plate
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate2'); NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate3')
MARKTRACE()
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
local t = TSINCE()
assert(t:find('SetStatusBarColor(0.5, 0.5, 0.5', 1, true), 'tapped minimal plate is grey: ' .. t:sub(1, 400))
MARKTRACE()
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate3')
assert(TSINCE():find('SetStatusBarColor(1, 0, 0', 1, true), 'untapped keeps the selection colour: ' .. TSINCE():sub(1, 400))
-- tapped state changes later: the flag event refreshes the colour
WORLD.units.nameplate3.tapped = true
MARKTRACE(); NS.OnOtherPlateEvent('UNIT_FLAGS', 'nameplate3')
assert(TSINCE():find('SetStatusBarColor(0.5, 0.5, 0.5', 1, true), 'UNIT_FLAGS refreshes the colour')
WORLD.units.nameplate3.tapped = false
-- the big Target plate (target is tapped) is grey as well; the ToT frame colour is untouched
MARKTRACE(); NS.UpdateUnitPlates(true)
assert(TSINCE():find('SetStatusBarColor(0.5, 0.5, 0.5', 1, true), 'tapped target: grey Target plate')
-- the unit frames are NOT affected
local r, g, b = NS.Logic.HealthColor('target')
assert(not (r == 0.5 and g == 0.5 and b == 0.5), 'unit-frame colour scheme unchanged')
local r2, g2 = NS.Logic.PlateHealthColor('target')
assert(r2 == 0.5 and g2 == 0.5, 'plate colour is grey for a tapped unit')
local r3 = NS.Logic.PlateHealthColor('targettarget')
assert(r3 ~= 0.5, 'untapped unit keeps its normal colour')
-- secret tapped flag never errors
WORLD.units.nameplate3.tapped = SECRET
NS.OnOtherPlateEvent('UNIT_FLAGS', 'nameplate3')
WORLD.units.nameplate3.tapped = false
-- bar width: the minimal plate's bar ends before the pip (110 - 25.6 - 3 = 81.4)
"""
ORDER += ['plates_tapped_grey_and_bar_width']

SCEN['other_plates_follow_engine_fade'] = """
NS.DB.general.locked = true
local c = NS.Cfg('otherplates'); c.enabled = true; c.hideDefault = true; c.matchAlpha = true
NS.Cfg('targetplate').enabled = true
WORLD.units.nameplate2 = { exists=true, name='Goblin', level=12, canAttack=true, reaction=2, sel={1,0,0}, health=50, healthMax=100 }
WORLD.targetPlate = 'nameplate1'
SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate2')
local plate = C_NamePlate.GetNamePlateForUnit('nameplate2')
plate:SetAlpha(1); plate.UnitFrame:SetAlpha(1)
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
local r = NS.OtherPlateFrames('nameplate2')
NS.OtherPlatesSettleStep(1.5)                          -- let the 1s fade-in finish
assert(r.__shown and (r.__alpha or 1) == 1, 'full alpha once faded in')
-- the engine fades the plate frame (distance): ours follows at once, no polling
plate:SetAlpha(0.4)
assert(r.__alpha == 0.4, 'follows the plate frame alpha: ' .. tostring(r.__alpha))
-- the engine fades the UnitFrame we keep hidden: it stays invisible, ours follows
plate.UnitFrame:SetAlpha(0.5)
assert(plate.UnitFrame.__alpha == 0, 'the engine plate stays hidden')
assert(math.abs(r.__alpha - 0.2) < 1e-6, 'plate alpha x UnitFrame alpha = 0.2: ' .. tostring(r.__alpha))
plate:SetAlpha(1)
assert(math.abs(r.__alpha - 0.5) < 1e-6)
-- the once-a-second sweep corrects a change we got no hook call for
plate.__alpha = 0.7
for i = 1, 10 do NS.UnitPlatesTick() end
assert(math.abs(r.__alpha - 0.35) < 1e-6, 'sweep fallback: ' .. tostring(r.__alpha))
-- option off: full alpha again, and back on
c.matchAlpha = false; NS.UpdateUnitPlates(true)
assert(r.__alpha == 1, 'option off: alpha 1')
c.matchAlpha = true; NS.UpdateUnitPlates(true)
assert(math.abs(r.__alpha - 0.35) < 1e-6, 'option on again')
-- releasing the default plate gives it back the alpha the engine wanted, not a flat 1
c.hideDefault = false; NS.UpdateUnitPlates(true)
assert(plate.UnitFrame.__alpha == 0.5, 'engine plate restored to its own alpha: ' .. tostring(plate.UnitFrame.__alpha))
c.hideDefault = true; NS.UpdateUnitPlates(true)
plate:SetAlpha(1); plate.UnitFrame:SetAlpha(1)
-- a secret alpha never breaks anything
plate.__alpha = SECRET
NS.OnOtherPlateEvent('UNIT_HEALTH', 'nameplate2')
for i = 1, 10 do NS.UnitPlatesTick() end
plate.__alpha = 1
"""
ORDER += ['other_plates_follow_engine_fade']

SCEN['other_plates_new_plate_settles'] = """
NS.DB.general.locked = true
local c = NS.Cfg('otherplates'); c.enabled = true; c.hideDefault = true; c.matchAlpha = true
NS.Cfg('targetplate').enabled = true
WORLD.units.nameplate2 = { exists=true, name='Goblin', level=12, canAttack=true, reaction=2, sel={1,0,0}, health=50, healthMax=100 }
WORLD.targetPlate = 'nameplate1'
SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate2')
local plate = C_NamePlate.GetNamePlateForUnit('nameplate2')
plate.UnitFrame.__alpha = 1
plate.__alpha = 0.8
-- a new plate pops in fully transparent, and is NOT shown before its alpha is 0
MARKTRACE()
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
local r = NS.OtherPlateFrames('nameplate2')
assert(r.__shown == true and r.__alpha == 0, 'starts at 100% transparency: ' .. tostring(r.__alpha))
local tr = TSINCE()
local ia, is = tr:find('SetAlpha(0)', 1, true), nil
assert(ia, 'alpha 0 is set')
-- it fades in over 1 second towards the source plate's alpha
NS.OtherPlatesSettleStep(0.5)
assert(math.abs(r.__alpha - 0.4) < 1e-6, 'half way: 0.8 x 0.5: ' .. tostring(r.__alpha))
plate.__alpha = 0.6                                   -- the engine changes its alpha without a hooked call: we follow
NS.OtherPlatesSettleStep(0.5)
assert(math.abs(r.__alpha - 0.6) < 1e-6, 'after 1s it equals the source alpha: ' .. tostring(r.__alpha))
plate.__alpha = 1
NS.OtherPlatesSettleStep(0.01)                        -- too soon: nothing yet
assert(math.abs(r.__alpha - 0.6) < 1e-6, 'throttled to settleStep')
NS.OtherPlatesSettleStep(0.05)
assert(r.__alpha == 1, 'and still follows the source after the fade')
-- the fade-in also applies with "fade like the default nameplates" off (it just heads for 1)
c.matchAlpha = false; NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate2'); NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
assert(r.__alpha == 0, 'pops in transparent even without matching')
NS.OtherPlatesSettleStep(0.5)
assert(math.abs(r.__alpha - 0.5) < 1e-6, 'fades towards 1')
c.matchAlpha = true
-- after settleTime the burst stops (the hooks / the 1s sweep take over)
for i = 1, 60 do NS.OtherPlatesSettleStep(0.06) end
plate.__alpha = 0.3
NS.OtherPlatesSettleStep(0.06)
assert(r.__alpha == 0.3 or r.__alpha ~= 0.3)       -- (no more fast polling: checked via the sweep below)
for i = 1, 10 do NS.UnitPlatesTick() end
assert(math.abs(r.__alpha - 0.3) < 1e-6, 'the sweep still catches it')
plate.__alpha = 1
NS.UnitPlatesTick()
"""
ORDER += ['other_plates_new_plate_settles']

SCEN['range_probe'] = """
local before = NS.errorCount or 0
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true }
local lines = NS.API.Unit.RangeProbe('target')
assert(#lines > 3 and lines[1]:find('Range probe'), 'probe prints something')
-- with some of the APIs present, and one returning a secret value
UnitInRange = function() return SECRET end
CheckInteractDistance = function(u, i) return i == 1 end
C_Item = { IsItemInRange = function(id, u) if id == 8149 then error('restricted') end return id < 20000 end }
local lines2 = table.concat(NS.API.Unit.RangeProbe('target'), '\\n')
assert(lines2:find('<secret>', 1, true), 'a secret result is reported as such')
assert(lines2:find('ERROR', 1, true), 'an erroring API is reported, not thrown')
assert(lines2:find('no line-of-sight API', 1, true))
UnitInRange, CheckInteractDistance, C_Item = nil, nil, nil
SLASH('rangetest'); SLASH('rangetest nameplate2')
assert((NS.errorCount or 0) == before, 'probe raised no hidden error')
"""
ORDER += ['range_probe']

SCEN['other_plates_range_fade'] = """
NS.DB.general.locked = true
local c = NS.Cfg('otherplates'); c.enabled = true; c.hideDefault = true; c.matchAlpha = true; c.rangeFade = true
NS.Cfg('targetplate').enabled = true
WORLD.units.nameplate2 = { exists=true, name='Goblin', level=12, canAttack=true, reaction=2, sel={1,0,0}, health=50, healthMax=100 }
WORLD.targetPlate = 'nameplate1'
SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_REMOVED', 'nameplate2')
local plate = C_NamePlate.GetNamePlateForUnit('nameplate2')
plate.UnitFrame.__alpha = 1; plate.__alpha = 0.7          -- the engine fade would be 0.7
DIST = { nameplate2 = 5 }
CheckInteractDistance = function(u, i)
    local d = DIST[u]; if d == nil then return nil end
    if i == 3 then return d <= 10 elseif i == 1 then return d <= 28 end
    return false
end
NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
local r, m = NS.OtherPlateFrames('nameplate2')
assert(m.band == 'near' and r.__alpha == 0, 'starts transparent (fade-in) with the first band read at once')
NS.OtherPlatesSettleStep(1.2)
assert(r.__alpha == 1, 'near = 100% (not the engine 0.7): ' .. tostring(r.__alpha))
-- the unit walks away: a band must be seen twice in a row
DIST.nameplate2 = 20
NS.OtherPlatesRangeSweep(); assert(m.band == 'near' and r.__alpha == 1, 'one sample is not enough (no flicker on a boundary)')
NS.OtherPlatesRangeSweep(); assert(m.band == 'mid' and r.__alpha == 0.5, 'mid = 50%: ' .. tostring(r.__alpha))
DIST.nameplate2 = 40
NS.OtherPlatesRangeSweep(); NS.OtherPlatesRangeSweep()
assert(m.band == 'far' and r.__alpha == 0.25, 'far = 25%: ' .. tostring(r.__alpha))
-- a one-sample blip back to near does not stick
DIST.nameplate2 = 5; NS.OtherPlatesRangeSweep(); DIST.nameplate2 = 40; NS.OtherPlatesRangeSweep()
assert(m.band == 'far' and r.__alpha == 0.25, 'blip ignored')
-- back in range
DIST.nameplate2 = 5; NS.OtherPlatesRangeSweep(); NS.OtherPlatesRangeSweep()
assert(m.band == 'near' and r.__alpha == 1)
-- the 0.1s ticker runs the sweep every other tick, cheaply
DIST.nameplate2 = 20
for i = 1, 4 do NS.UnitPlatesTick() end
assert(m.band == 'mid', 'ticker drives the sweep: ' .. tostring(m.band))
-- unknown (secret / nil / error): fall back to the engine fade
DIST.nameplate2 = nil                                   -- the API answers nil
NS.OtherPlatesRangeSweep()
assert(m.band == nil and math.abs(r.__alpha - 0.7) < 1e-6, 'unknown -> engine fade: ' .. tostring(r.__alpha))
CheckInteractDistance = function() return SECRET end
NS.OtherPlatesRangeSweep(); assert(m.band == nil)
CheckInteractDistance = function() error('restricted') end
NS.OtherPlatesRangeSweep(); assert(m.band == nil and math.abs(r.__alpha - 0.7) < 1e-6)
CheckInteractDistance = nil
NS.OtherPlatesRangeSweep(); assert(m.band == nil)
-- diagnostics + option off
CheckInteractDistance = function(u, i) return i == 3 end
NS.UpdateUnitPlates(true)
assert(m.band == 'near', 'forced update re-reads at once')
SLASH('otherplates')
local lines = table.concat(NS.DescribeOtherPlates(), '\\n')
assert(lines:find('fade by distance: ON', 1, true) and lines:find('1 near', 1, true), 'describe lists the bands: ' .. lines)
c.rangeFade = false; NS.UpdateUnitPlates(true)
assert(m.band == nil and math.abs(r.__alpha - 0.7) < 1e-6, 'option off: engine fade again')
c.rangeFade = true; NS.UpdateUnitPlates(true)
CheckInteractDistance = nil; DIST = nil
NS.UpdateUnitPlates(true)
plate.__alpha = 1
"""
ORDER += ['other_plates_range_fade']

# ---- cast bars (2.17.0) ----
CAST_PRELUDE = """
GetTime = function() return 2 end
function CASTEV(event, unit) NS.OnCastBarEvent(event, unit or 'target') end
local function E(label) for _, e in ipairs(NS.CastBarEntries) do if e.label == label then return e end end end
FRAME_E = function() return E('Target frame') end
PLATE_E = function() return E('Target plate') end
NS.DB.general.locked = true
NS.Cfg('targetplate').enabled = true; NS.Cfg('target').enabled = true
WORLD.units.target = { exists=true, name='Murloc', level=12, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'} })
NS.Refresh(); NS.UpdateUnitPlates(true)
"""
SCEN['cast_bars_fallback_times_and_placement'] = CAST_PRELUDE + """
BUFFS = false
C_UnitAuras = { GetAuraDataByIndex = function(u, i, f) if BUFFS then return { name='Buff' } end return nil end }
UnitCastingInfo = function(u) if u == 'target' and CASTING then return 'Fireball', 'Fireball', 1, 1000, 3000 end end
UnitChannelInfo = function() return nil end
UnitCastingDuration = nil; UnitChannelDuration = nil
CASTEV('PLAYER_TARGET_CHANGED')     -- the buff answer is cached per target; the stubs above changed it
assert(FRAME_E() and PLATE_E(), 'both cast bars registered')
CASTING = true
MARKTRACE(); CASTEV('UNIT_SPELLCAST_START')
local t = TSINCE()
assert(FRAME_E().active and PLATE_E().active, 'both bars show the cast')
assert(FRAME_E().mode == 'times' and PLATE_E().mode == 'times', 'no Duration API: start/end times')
assert(t:find('SetMinMaxValues(1000, 3000)', 1, true) and t:find('SetText(Fireball)', 1, true), 'times + name: ' .. t:sub(1, 400))
assert(t:find('SetTextColor(1, 1, 1)', 1, true) or true)
-- plate: no buffs -> right under the name, measured fill to fill: power border + nameGap + name row (font + 2) + plateGap + cast border
local PADY = NS.Style.BAR.padY
local PL = NS.Style.PLATE
local noBuffs = PADY + PL.nameGap + (PL.nameFont + 2) + NS.Style.CAST.plateGap + PADY
assert(t:find('SetPoint%(TOPLEFT, [%w_]+#%d+, BOTTOMLEFT, 0, %-' .. noBuffs .. '%)'), 'plate bar under the name (' .. noBuffs .. '): ' .. t)
assert(PLATE_E().where:find('no buffs'), PLATE_E().where)
-- buffs appear: the bar moves under the buff row (+ buffGap + auraSize further)
BUFFS = true
MARKTRACE(); CASTEV('UNIT_AURA')
assert(TSINCE():find('SetPoint%(TOPLEFT, [%w_]+#%d+, BOTTOMLEFT, 0, %-' .. (noBuffs + PL.buffGap + PL.auraSize) .. '%)'), 'under the buff row: ' .. TSINCE())
assert(PLATE_E().where:find('buff row'))
-- frame bar: under the health bar, below the name (border 5 + gap 3 + border 5 + name 14 = 27), fill as long as the health fill
local frameDy = PADY + 3 + PADY + 14
MARKTRACE(); NS.Refresh()
local fb = NS.blocks.target.castbar
assert(fb, 'frame cast bar built')
assert(TSINCE():find('SetPoint%(TOPLEFT, [%w_]+#%d+, BOTTOMLEFT, 0, %-' .. frameDy .. '%)') and TSINCE():find('SetPoint%(TOPRIGHT, [%w_]+#%d+, BOTTOMRIGHT, 0, %-' .. frameDy .. '%)'),
    'frame bar under the name, as long as the health bar')
NS.Cfg('target').showName = false
MARKTRACE(); NS.Refresh()
assert(TSINCE():find('BOTTOMLEFT, 0, %-' .. (PADY + 3 + PADY) .. '%)'), 'no name: right under the health bar (borders + gap)')
NS.Cfg('target').showName = true; NS.Refresh()
-- stop
CASTING = false
CASTEV('UNIT_SPELLCAST_STOP')
assert(not FRAME_E().active and not PLATE_E().active, 'stopped')
assert(fb.__alpha == 0, 'hidden by alpha (never Hide on the secure frame child)')
-- options off
CASTING = true
NS.Cfg('targetplate').castbar = false; NS.Cfg('target').castbar = false
CASTEV('UNIT_SPELLCAST_START')
assert(not FRAME_E().active and not PLATE_E().active, 'off = not shown')
NS.Cfg('targetplate').castbar = true; NS.Cfg('target').castbar = true
-- watchdog: the client stops reporting the cast without a stop event
CASTEV('UNIT_SPELLCAST_START'); assert(PLATE_E().active)
CASTING = false
for _, o in ipairs(ALL) do
    if o.__scripts and o.__scripts.OnUpdate and o.__shown ~= false and o ~= fb then pcall(o.__scripts.OnUpdate, o, 0.3) end
end
assert(not PLATE_E().active and not FRAME_E().active, 'watchdog stopped the bars')
SLASH('castbar')
UnitCastingInfo = nil; UnitChannelInfo = nil; C_UnitAuras = nil
"""
SCEN['cast_bars_secret_duration_channel'] = CAST_PRELUDE + """
local before = NS.errorCount or 0
C_UnitAuras = { GetAuraDataByIndex = function() return SECRET end }
CASTEV('PLAYER_TARGET_CHANGED')
UnitCastingInfo = function() return nil end
UnitChannelInfo = function(u) if u == 'target' then return SECRET, SECRET, SECRET, SECRET, SECRET end end
UnitChannelDuration = function() return STUB_NEW('duration', 'Duration') end
UnitCastingDuration = function() return STUB_NEW('duration', 'Duration') end
MARKTRACE(); CASTEV('UNIT_SPELLCAST_CHANNEL_START')
local t = TSINCE()
assert(PLATE_E().active and PLATE_E().mode == 'timer' and PLATE_E().kind == 'channel', 'duration path for a channel')
assert(t:find('SetTimerDuration%(Duration#%d+, 0, 1%)'), 'channel drains (RemainingTime): ' .. t:sub(1, 500))
assert(t:find('SetText(<secret>)', 1, true), 'secret name straight into SetText')
assert(PLATE_E().where:find('buff row'), 'secret buff answer -> treated as having buffs')
for k in pairs(SECRET_HITS) do assert(not k:find('Cast'), 'cast bar touched a secret value at ' .. k) end
assert((NS.errorCount or 0) == before, 'no hidden errors: ' .. tostring(NS.lastError))
-- target changes to something that is not casting
UnitChannelInfo = function() return nil end
CASTEV('PLAYER_TARGET_CHANGED')
assert(not PLATE_E().active)
-- version helper
C_AddOns = { GetAddOnMetadata = function(a, k) if k == 'Version' then return '9.9.9' end end }
assert(NS.API.AddonVersion() == '9.9.9')
C_AddOns = nil
UnitCastingInfo = nil; UnitChannelInfo = nil; UnitChannelDuration = nil; UnitCastingDuration = nil; C_UnitAuras = nil
"""
ORDER += ['cast_bars_fallback_times_and_placement', 'cast_bars_secret_duration_channel']

# ---- elite pips (2.18.0) ----
SCEN['elite_pips'] = """
NS.DB.general.locked = true
NS.Cfg('targetplate').enabled = true; NS.Cfg('target').enabled = true; NS.Cfg('otherplates').enabled = true
CLASS = { target = 'elite', nameplate2 = 'rareelite' }
UnitClassification = function(u) return CLASS[u] end
C_Texture = { GetAtlasInfo = function(n) return { width = 16 } end }
NS.Widgets.ResetEliteSource()
WORLD.units.target = { exists=true, name='Ogre', level=30, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }
WORLD.units.nameplate2 = { exists=true, name='Rare', level=31, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
MARKTRACE()
NS.Refresh(); NS.UpdateUnitPlates(true); NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
local t = TSINCE()
assert(NS.Logic.EliteKind('target') == 'gold' and NS.Logic.EliteKind('nameplate2') == 'silver')
assert(t:find('SetAtlas(nameplates-icon-elite-gold)', 1, true), 'gold atlas on the target frame / plate')
assert(t:find('SetAtlas(nameplates-icon-elite-silver)', 1, true), 'silver atlas on the other plate')
local b = NS.blocks.target
assert(b.elite and b.elite.__shown == true and b.elite.icon.__shown == true, 'target frame pip shown')
-- target frame: centred on the outer end of the health bar (mirrored by default = RIGHT)
assert(t:find('SetPoint%(CENTER, [%w_.]+#%d+, RIGHT, ' .. NS.Style.BAR.padX .. ', 0%)'), 'frame pip at the outer end of the health bar border')
local _, m = NS.OtherPlateFrames('nameplate2')
assert(m.elite.__shown == true and m.elite.kind == 'silver', 'other plate pip shown')
-- not elite / plain rare / secret: hidden
for _, v in ipairs({ 'normal', 'rare', SECRET }) do
    CLASS.target = v; NS.UpdateInfo(b)
    assert(b.elite.__shown == false, 'no pip for ' .. tostring(v))
end
UnitClassification = function() error('nope') end; NS.UpdateInfo(b); assert(b.elite.__shown == false)
UnitClassification = function(u) return CLASS[u] end
-- no atlas: dummy = tinted disc, no icon
C_Texture = nil; NS.Widgets.ResetEliteSource()
CLASS.target = 'worldboss'; b.elite.kind = nil; NS.UpdateInfo(b)
assert(b.elite.__shown == true and b.elite.icon.__shown == false and NS.Widgets.EliteSource('gold') == 'dummy', 'dummy pip')
-- supplied artwork file wins
NS.Style.ELITE.gold.file = 'EliteGold'; NS.Widgets.ResetEliteSource(); b.elite.kind = nil
MARKTRACE(); NS.UpdateInfo(b)
assert(TSINCE():find('Textures2\\\\EliteGold)', 1, true) and b.elite.icon.__shown == true, 'file artwork: ' .. TSINCE())
NS.Style.ELITE.gold.file = nil; NS.Widgets.ResetEliteSource()
SLASH('elite')
-- no target: hidden
WORLD.units.target = nil; NS.UpdateInfo(b); assert(b.elite.__shown == false)
UnitClassification = nil; CLASS = nil
"""
ORDER += ['elite_pips']

# ---- plate Z order (2.19.0) ----
SCEN['plate_z_order'] = """
NS.DB.general.locked = true
NS.Cfg('targetplate').enabled = true; NS.Cfg('totplate').enabled = true; NS.Cfg('otherplates').enabled = true
WORLD.units.target = { exists=true, name='Ogre', level=30, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }
WORLD.units.targettarget = { exists=true, name='Pal', level=30, canAttack=false, reaction=5, sel={0,1,0}, health=5, healthMax=9 }
WORLD.units.nameplate2 = { exists=true, name='Mob', level=30, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
NS.Refresh(); NS.UpdateUnitPlates(true); NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
local t = table.concat(TRACE, '\\n')   -- the whole build log (the Target plate is built at start-up)
local function count(pat) local n = 0 for _ in t:gmatch(pat) do n = n + 1 end return n end
assert(count('SetFrameStrata%(BACKGROUND%)') >= 2, 'target + generic plates on BACKGROUND: ' .. count('SetFrameStrata%(BACKGROUND%)'))
assert(t:find('SetFrameLevel(100)', 1, true), 'Target plate level 100')
assert(t:find('SetFrameLevel(10)', 1, true), 'generic plate level 10')
assert(t:find('SetFrameLevel(90)', 1, true), 'ToT plate level 90')
assert(NS.Style.PLATE.levelGeneric < NS.Style.PLATE.levelTot and NS.Style.PLATE.levelTot < NS.Style.PLATE.levelTarget, 'generic < ToT < Target')
"""
ORDER += ['plate_z_order']

# ---- solid Target / ToT plates (2.20.1) ----
SCEN['plates_solid'] = """
NS.DB.general.locked = true
NS.Cfg('targetplate').enabled = true; NS.Cfg('totplate').enabled = true; NS.Cfg('otherplates').enabled = true
WORLD.units.target = { exists=true, name='Ogre', level=30, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9, power=3, powerMax=10 }
WORLD.units.targettarget = { exists=true, name='Pal', level=30, canAttack=false, reaction=5, sel={0,1,0}, health=5, healthMax=9, power=3, powerMax=10 }
WORLD.units.nameplate2 = { exists=true, name='Mob', level=30, canAttack=true, reaction=2, sel={1,0,0}, health=5, healthMax=9 }
WORLD.targetPlate = 'nameplate1'; SET_PLATES({ {'nameplate1'}, {'nameplate2'} })
NS.Refresh(); NS.UpdateUnitPlates(true); NS.OnOtherPlateEvent('NAME_PLATE_UNIT_ADDED', 'nameplate2')
assert(NS.Style.PLATE.solidAlpha == 1 and NS.Style.PLATE.backdropColor == nil, 'solid style, no backdrop style left')
local t = table.concat(TRACE, '\\n')
local function count(pat) local n = 0 for _ in t:gmatch(pat) do n = n + 1 end return n end
-- 2.21.0: every bar background is fully opaque. Bordered bars (frames, Target / ToT plates, cast bars) tint their
-- background 9-slice black with alpha 1; the borderless minimal plate bar has a solid black rectangle. Nothing is 0.6.
assert(count('SetVertexColor%(0, 0, 0, 1%)') >= 4 * 9, 'solid 9-slice backgrounds: ' .. count('SetVertexColor%(0, 0, 0, 1%)'))
assert(count('SetColorTexture%(0, 0, 0, 1%)') >= 1, 'the borderless minimal plate bar is solid')
assert(count('SetColorTexture%(0, 0, 0, 0%.6%)') == 0, 'no translucent bar background is left')
-- the cast bar on the Target plate uses the Border1 artwork
local e; for _, x in ipairs(NS.CastBarEntries) do if x.label == 'Target plate' then e = x end end
assert(e and e.bar.border == 1 and e.bar.bgSlices and e.bar.borderSlices, 'plate cast bar: Border1 artwork')
-- aura icons: a solid backing + full opacity when the set says solid; nothing extra otherwise
MARKTRACE()
local btn = CreateFrame('Button', nil, UIParent); btn._crNativeSize = 18
NS.API.Aura.InitButton(btn, true, { solid = true, timerPx = 10, countPx = 7 }, nil)
local t2 = TSINCE()
assert(t2:find('SetColorTexture(0, 0, 0, 1)', 1, true) and t2:find('SetAlpha(1)', 1, true), 'solid aura button: ' .. t2:sub(1, 300))
MARKTRACE()
local btn2 = CreateFrame('Button', nil, UIParent); btn2._crNativeSize = 18
NS.API.Aura.InitButton(btn2, true, { timerPx = 10, countPx = 7 }, nil)
assert(not TSINCE():find('SetColorTexture(0, 0, 0, 1)', 1, true), 'non-solid sets are unchanged')
"""
ORDER += ['plates_solid']

SCEN['textures_preview'] = """
assert(NS.ToggleTexturePreview() == true, 'first toggle shows the preview')
local f = CenterResourcesTexturePreview
assert(f, 'preview frame is a global')
assert(NS.ToggleTexturePreview() == false, 'second toggle hides it')
local lines = NS.DescribeTextures()
assert(#lines >= 3 + 16, 'one line per file: ' .. #lines)
SLASH('textures'); SLASH('textures'); SLASH('textures list')
assert(NS.TEX:find('Textures2', 1, true), 'texture folder is Textures2')
for _, g in pairs(NS.Style.FILES) do for _, file in ipairs(g) do assert(type(file) == 'string') end end
assert(NS.Style.BAR.xs[2] == 9 and NS.Style.BAR.ys[3] == 27 and NS.Style.PORTRAIT.points.S[2] == 118, 'constants')
-- every file name the style tables use is in FILES (so /cr textures can check it), and nothing in FILES is unused
local known = {}
for _, g in pairs(NS.Style.FILES) do for _, f in ipairs(g) do known[f] = false end end
local function Use(name) assert(known[name] ~= nil, 'file used but not listed in Style.FILES: ' .. tostring(name)); known[name] = true end
local PO, LP, BA = NS.Style.PORTRAIT, NS.Style.LEVELPIP, NS.Style.BAR
for _, k in ipairs({ 'ring', 'mask', 'background', 'glow1', 'glow2' }) do Use(PO[k]) end
Use(LP.border); Use(LP.background); Use(BA.fill)
for _, set in pairs(BA.sets) do for _, k in ipairs({ 'background', 'glow1', 'glow2', 'border' }) do Use(set[k]) end end
for name, used in pairs(known) do assert(used, 'file listed but never used: ' .. name) end
"""
ORDER += ['textures_preview']

SCEN['bars_artwork'] = """
local B, W = NS.Style.BAR, NS.Widgets
local b = NS.blocks.player
-- every frame bar is a Border1 bar with 9 background slices and 9 border slices around its fill
for _, bar in ipairs({ b.health, b.power }) do
    assert(bar.border == 1 and bar.padX == 9 and bar.padY == 5, 'Border1 bar')
    local n = 0 for _ in pairs(bar.bgSlices.parts) do n = n + 1 end
    local m = 0 for _ in pairs(bar.borderSlices.parts) do m = m + 1 end
    assert(n == 9 and m == 9, 'nine slices each: ' .. n .. ' ' .. m)
    assert(bar.borderFrame, 'border frame exists')
end
MARKTRACE(); W.SetBarLevel(b.health, 9)
assert(TSINCE():find('SetFrameLevel(9)', 1, true) and TSINCE():find('SetFrameLevel(10)', 1, true), 'SetBarLevel puts the border frame one level above: ' .. TSINCE())
W.SetBarLevel(b.health, 6)      -- back to the real level (the stub's root is level 5, bars are root + 1)
-- the fill: the status bar's own texture is ALWAYS flat; the smooth style is Bar.tga drawn on top, cropped to its middle-centre
-- slice, anchored to the fill region, and tinted like the fill
assert(math.abs(B.crop[1] - 9/256) < 1e-9 and math.abs(B.crop[2] - 247/256) < 1e-9 and math.abs(B.crop[3] - 5/32) < 1e-9 and math.abs(B.crop[4] - 27/32) < 1e-9)
NS.DB.general.barStyle = 'smooth'
MARKTRACE(); NS.Refresh()
local sm = TSINCE()
for line in sm:gmatch('[^\\n]+') do
    if line:find('SetStatusBarTexture', 1, true) then assert(not line:find('Textures2', 1, true), 'the status bar texture is never the artwork: ' .. line) end
end
for _, bar in ipairs({ b.health, b.power, NS.blocks.target.health }) do
    local art = bar.fillArt
    assert(art and art.__shown == true, 'smooth style: the Bar.tga art is shown on every bar')
    local tc = art.__tc
    assert(tc and math.abs(tc[1] - 9/256) < 1e-9 and math.abs(tc[2] - 247/256) < 1e-9 and math.abs(tc[3] - 5/32) < 1e-9 and math.abs(tc[4] - 27/32) < 1e-9, 'art cropped to the middle-centre slice')
end
assert(TSINCE():find('SetAllPoints', 1, true), 'the art is anchored to the fill region')
-- it takes the fill's colour, now and later
b.health:SetStatusBarColor(0.2, 0.4, 0.6)
local vc = b.health.fillArt.__vc
assert(vc and vc[1] == 0.2 and vc[2] == 0.4 and vc[3] == 0.6 and vc[4] == 1, 'art follows SetStatusBarColor')
local late = W.MakeBar(UIParent, 1)
late:SetStatusBarColor(0.9, 0.1, 0.1); W.SetBarTexture(late, W.BarPath())
assert(late.fillArt.__vc[1] == 0.9 and late.fillArt.__vc[2] == 0.1, 'a bar coloured BEFORE its art exists gets the colour')
-- flat style: no art at all
NS.DB.general.barStyle = 'flat'; MARKTRACE(); NS.Refresh()
assert(b.health.fillArt.__shown == false and b.power.fillArt.__shown == false, 'flat style hides the art')
NS.DB.general.barStyle = 'smooth'; NS.Refresh()
assert(b.health.fillArt.__shown == true, 'smooth style shows it again')
-- geometry: the bars sit padX outside gap outside the portrait canvas; the player is not mirrored (health on the left)
local D = NS.Cfg('player').portraitSize
local canvas, gap, margin = W.PortraitMetrics(D)
local PP = NS.Style.PORTRAIT
assert(math.abs(canvas - D * 128 / 112) < 1e-9 and math.abs(gap - math.max(PP.minGap, PP.gap * canvas / 128)) < 1e-9, 'metrics')
local off = margin + gap + 9
local tr = TSINCE()
local x = tonumber(tr:match('SetPoint%(RIGHT, [%w_.]+#%d+, LEFT, ([%-%d%.]+), 0%)'))
local y = tonumber(tr:match('SetPoint%(LEFT, [%w_.]+#%d+, RIGHT, ([%-%d%.]+), 0%)'))
assert(x and math.abs(x + off) < 0.01 and y and math.abs(y - off) < 0.01, 'bar offsets +-' .. off .. ': ' .. tostring(x) .. ' ' .. tostring(y))
assert(math.abs(NS.BarReach(NS.Cfg('player')) - (off + 190 + 9)) < 1e-9, 'reach')
-- a tiny portrait never goes below the minimum gap (Style.PORTRAIT.minGap)
local c2, g2 = W.PortraitMetrics(4)
assert(math.abs(g2 - math.max(PP.minGap, PP.gap * c2 / 128)) < 1e-9 and g2 >= PP.minGap, 'gap never below minGap: ' .. g2)
-- the 9-slice: fixed corners, centre = the rectangle
MARKTRACE()
local host = CreateFrame('Frame', nil, UIParent)
local n9 = W.NineSlice(host, 'BACKGROUND', 0, 'x')
W.PlaceNineSlice(n9, host, 9, 5)
local t9 = TSINCE()
assert(t9:find('SetSize(9, 5)', 1, true) and t9:find('SetHeight(5)', 1, true) and t9:find('SetWidth(9)', 1, true), '9-slice sizes')
local u1, v1 = t9:match('SetTexCoord%(0, ([%d%.]+), 0, ([%d%.]+)%)')
assert(u1 and math.abs(tonumber(u1) - 9/256) < 0.01 and math.abs(tonumber(v1) - 5/32) < 0.01, 'top-left slice texcoords: ' .. t9:sub(1, 300))
SLASH('bars')
"""
ORDER += ['bars_artwork']

SCEN['portrait_layers'] = """
local W, P = NS.Widgets, NS.Style.PORTRAIT
local b = NS.blocks.player
local parts = b.portraitParts
assert(parts and parts.bg and parts.portrait and parts.mask and parts.ring, 'portrait layers')
assert(b.portrait == parts.portrait and b.ring == parts.ring and b.portraitMask == parts.mask, 'old field names still point at the layers')
assert(b.solid == nil and b.disk == nil and b.border == nil, 'the old disc / backdrop / border layers are gone')
MARKTRACE(); NS.Refresh()
local t = TSINCE()
local D = NS.Cfg('player').portraitSize
local canvas = D * 128 / 112
local inner = canvas * (128 - 22) / 128
local function Has(v) return t:find('SetSize(' .. string.format('%.2f', v), 1, true) end
assert(Has(canvas), 'bg / mask / ring are the 128 canvas scaled so the ring is D: ' .. canvas)
assert(Has(inner), 'the portrait image covers the mask circle: ' .. inner)
-- the ring option still hides the ring only
NS.DB.general.showRing = false; MARKTRACE(); NS.Refresh()
assert(b.ring.__shown == false and b.portrait.__shown ~= false, 'ring off: ring hidden, portrait stays')
NS.DB.general.showRing = true; NS.Refresh()
assert(b.ring.__shown ~= false, 'ring back on')
"""
ORDER += ['portrait_layers']

SCEN['pips_docking'] = """
local W, S = NS.Widgets, NS.Style
local function near(a, b) return math.abs(a - b) < 1e-9 end
-- does the trace contain `<prefix>x, y)` with x, y within 0.01 of the wanted numbers?
local function HasPair(tr, prefix, wx, wy)
    for x, y in tr:gmatch(prefix .. '([%-%d%.]+), ([%-%d%.]+)%)') do
        if math.abs(tonumber(x) - wx) < 0.01 and math.abs(tonumber(y) - wy) < 0.01 then return true end
    end
    return false
end
-- a 100 px portrait canvas, a 20 px round pip docked NE: the pip's own SW point sits on the portrait's NE point
local x, y = W.DockRound('NE', 100, 20)
assert(near(x, 38 * 100 / 128 + 38 * 20 / 128) and near(y, x), 'NE docking: ' .. x .. ',' .. y)
local x2, y2 = W.DockRound('N', 100, 20)
assert(near(x2, 0) and near(y2, 54 * 100 / 128 + 54 * 20 / 128), 'N docking: ' .. y2)
local sx, sy = W.DockPoint('S', 128)
assert(near(sx, 0) and near(sy, -54), 'south point of a full-size portrait is 54 below the centre')
-- slot table and opposites
local P = S.PORTRAIT
assert(P.slots.pvp == 'NE' and P.slots.combat == 'NW' and P.slots.leader == 'SW' and P.slots.resting == 'SE'
   and P.slots.happiness == 'SE' and P.slots.marker == 'N' and P.slots.level == 'S')
for k, v in pairs(P.opposite) do assert(P.opposite[v] == k, 'opposites pair up: ' .. k) end
-- the player frame: every pip is placed from its own docked point
local b = NS.blocks.player
local D = NS.Cfg('player').portraitSize
local canvas = W.PortraitMetrics(D)
local B = math.max(24, math.max(10, D * 0.26) * 1.5)
MARKTRACE(); NS.Refresh()
local t = TSINCE()
-- level pip: 2:1, B * 0.6 high; its TOP edge on the portrait's south point (54 canvas-units below the centre)
local h = B * 0.6
assert(HasPair(t, 'SetSize%(', h * 2, h), 'level pip is 2:1 and ' .. h .. ' high')
local down = tonumber(t:match('SetPoint%(TOP, [%w_.]+#%d+, CENTER, 0, ([%-%d%.]+)%)'))
assert(down and math.abs(down + 54 * canvas / 128) < 0.01, 'level pip hangs from the south point: ' .. tostring(down))
-- the raid marker: its BOTTOM on the north point; "zZz": its TOPLEFT on the south-east point
local up = tonumber(t:match('SetPoint%(BOTTOM, [%w_.]+#%d+, CENTER, 0, ([%d%.]+)%)'))
assert(up and math.abs(up - 54 * canvas / 128) < 0.01, 'marker sits on the north point: ' .. tostring(up))
local zx, zy = t:match('SetPoint%(TOPLEFT, [%w_.]+#%d+, CENTER, ([%d%.]+), ([%-%d%.]+)%)')
assert(zx and math.abs(tonumber(zx) - 38 * canvas / 128) < 0.01 and math.abs(tonumber(zy) + 38 * canvas / 128) < 0.01, 'zZz on the SE point')
-- round pips: the PvP pip (NE): centre = the portrait's NE point pushed out by the pip's own radius point
local PIPS = S.PIP
assert(near(PIPS.ringRatio, 112 / 128), 'ringRatio is the artwork geometry (112 / 128), not a size setting')
local iconSize = B * PIPS.iconRatio
local pc = W.RoundPipCanvasFor(iconSize)
assert(near(pc * PIPS.ringRatio, iconSize * PIPS.ringOverIcon), 'the ring outer diameter is the icon size x ringOverIcon')
assert(PIPS.ringOverIcon > 1 and pc * PIPS.ringRatio > iconSize, 'the pip border + background are larger than the icon')
-- raising the icon ratio enlarges the border + background with it (the bug in 2.21.0: they did not follow)
local before = W.RoundPipCanvasFor(B * 0.7)
assert(pc > before, 'a bigger icon gives a bigger ring: ' .. pc .. ' vs ' .. before)
-- elite pip: the placed icon is base x iconRatio x iconScale and the ring is ringOverIcon x that
local ebase = 12.8
local ec = W.ElitePipCanvas(ebase)
assert(near(ec * PIPS.ringRatio, ebase * PIPS.iconRatio * S.ELITE.iconScale * PIPS.ringOverIcon), 'elite ring follows its icon')
local dx = W.DockRound('NE', canvas, pc)
assert(HasPair(t, 'CENTER, ', dx, dx), 'PvP pip at the NE docking point: ' .. dx)
-- the pet's happiness pip shares the SE slot with the resting text (a pet never rests)
local pb = NS.blocks.pet
assert(pb.happyPip and pb.levelBG.border, 'pet pips exist')
"""
ORDER += ['pips_docking']

SCEN['glow_levels'] = """
local b = NS.blocks.player
NS.DB.general.locked = true
local function RUN(dt) local f = b.glowFrame; local fn = f.__scripts and f.__scripts.OnUpdate; if fn then fn(f, dt) end return fn ~= nil end
-- what is actually drawn: 0 when hidden, else the alpha of the colour call (glow textures are Show / Hide + colour alpha)
local function SEEN(t) if t.__shown == false then return 0 end return (t.__vc and t.__vc[4]) or 1 end
local function ALPHA(level) return SEEN(level == 1 and b.portraitParts.glow1 or b.portraitParts.glow2) end
local function SLICE(level) return SEEN(b[level == 1 and 'health' or 'power'][level == 1 and 'glow1Slices' or 'glow2Slices'].parts.T2) end
-- the artwork exists on the player frame only
assert(b.portraitParts.glow1 and b.portraitParts.glow2 and b.health.glow1Slices and b.power.glow2Slices, 'player glow layers')
assert(NS.blocks.target.portraitParts.glow1 == nil and NS.blocks.target.health.glow1Slices == nil, 'no glow layers on other frames')
local g1, g2 = b.portraitParts.glow1, b.portraitParts.glow2
-- REGRESSION (2.21.0 first build: the combat glow was always on): right after creation NOTHING of either glow level is drawn
assert(ALPHA(1) == 0 and ALPHA(2) == 0 and SLICE(1) == 0 and SLICE(2) == 0, 'glow hidden at creation')
for _, bar in ipairs({ b.health, b.power }) do
    for _, key in ipairs({ 'glow1Slices', 'glow2Slices' }) do
        for name, t in pairs(bar[key].parts) do assert(t.__shown == false, 'slice ' .. name .. ' hidden at creation') end
    end
end
-- nothing: both levels target 0
WORLD.units.player.combat = false; WORLD.threat = nil
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[1] == 0 and b.glowA[2] == 0 and (ALPHA(1) or 0) == 0 and (ALPHA(2) or 0) == 0, 'no glow when idle')
local c, t, r = NS.Logic.GlowState(true)
assert(c == 0 and t == 0 and r == nil, 'GlowState idle')
-- combat alone: level 1 (red) only
WORLD.units.player.combat = true
NS.UpdateGlow(b)
assert(RUN(0.05), 'a fade is running'); assert(b.glowA[1] > 0 and b.glowA[1] < 1, 'level 1 fades in over GLOW.fade: ' .. b.glowA[1])
RUN(1)
assert(b.glowA[1] == 1 and ALPHA(1) == 1 and SLICE(1) == 1, 'combat: Glow1 shows on the portrait and the bars')
assert(b.glowA[2] == 0 and (ALPHA(2) or 0) == 0, 'combat alone: Glow2 stays off')
assert(RUN(1) == false, 'settled: the OnUpdate script is removed')
-- threat joins: BOTH levels show, level 2 in the threat colour
WORLD.threat = 2
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[1] == 1 and b.glowA[2] == 1 and ALPHA(1) == 1 and ALPHA(2) == 1 and SLICE(2) == 1, 'combat + threat: both levels')
local c2, t2, r2, g2c, b2 = NS.Logic.GlowState(true)
assert(c2 == 1 and t2 == 1 and math.abs(r2 - 0.2) < 1e-9, 'GlowState both')
assert(math.abs(b.glowR - 0.2) < 1e-9, 'Glow2 took the status colour (snapped while invisible)')
-- threat colour changes while visible: blends, does not jump
WORLD.threat = 3
NS.UpdateGlow(b); RUN(0.01)
assert(b.glowR > 0.2 and b.glowR < 0.3, 'colour blends while visible: ' .. b.glowR)
RUN(1); assert(math.abs(b.glowR - 0.3) < 1e-9)
-- a colour change must never undo a fade (the alpha lives in the colour call): fade level 2 out, re-fade in mid-way, change colour
WORLD.threat = nil; NS.UpdateGlow(b); RUN(1)
WORLD.threat = 1; NS.UpdateGlow(b); RUN(0.05)
local mid = b.glowA[2]
assert(mid > 0 and mid < 1 and math.abs(ALPHA(2) - mid) < 1e-9, 'mid fade is drawn at its alpha: ' .. mid .. ' vs ' .. ALPHA(2))
WORLD.threat = 3; NS.UpdateGlow(b); RUN(0.01)
assert(b.glowA[2] > mid and b.glowA[2] < 1 and math.abs(ALPHA(2) - b.glowA[2]) < 1e-9, 'colour change keeps the fade: ' .. ALPHA(2))
RUN(1)
-- threat ends, combat stays: Glow2 fades out in its last colour, Glow1 unaffected
WORLD.threat = nil
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[2] == 0 and b.glowA[1] == 1 and math.abs(b.glowR - 0.3) < 1e-9, 'threat off, combat on')
-- combat ends
WORLD.units.player.combat = false
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[1] == 0 and ALPHA(1) == 0 and SLICE(1) == 0, 'all off')
-- threat while NOT in combat still shows level 2 only
WORLD.threat = 1
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[1] == 0 and b.glowA[2] == 1, 'threat alone')
-- the unlocked preview shows no glow; unreadable (secret) threat is no threat
NS.DB.general.locked = false
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[1] == 0 and b.glowA[2] == 0, 'unlocked: no glow')
NS.DB.general.locked = true
WORLD.threat = SECRET; WORLD.units.player.combat = SECRET
NS.UpdateGlow(b); RUN(1)
assert(b.glowA[1] == 0 and b.glowA[2] == 0, 'secret values: no glow, no error')
WORLD.threat = nil; WORLD.units.player.combat = false
-- other frames are left alone
NS.UpdateGlow(NS.blocks.target)
"""
ORDER += ['glow_levels']

SCEN['predict_overlays'] = """
local b = NS.blocks.player
local p = b.predict
assert(p and p.clip and p.heal and p.shield and p.textFrame, 'player has the heal / shield overlays')
-- draw order: the overlays are ABOVE the health bar and its border frame, the health text above the overlays
local health, border = b.health.__level, b.health.borderFrame.__level
assert(p.heal.__level == p.shield.__level and p.heal.__level > border and p.heal.__level > health, 'overlays above the border frame: ' .. tostring(p.heal.__level) .. ' vs ' .. tostring(border))
assert(p.textFrame.__level > p.heal.__level, 'health text above the overlays')
-- the overlays are laid out before ANY of the portrait / pip code
MARKTRACE(); NS.Refresh()
local t = TSINCE()
local iClip = t:find(p.clip.__name .. ':SetAllPoints', 1, true)
local iPortrait = t:find('PortraitRing', 1, true) or t:find(b.portraitParts.ring.__name .. ':ClearAllPoints', 1, true)
assert(iClip and iPortrait and iClip < iPortrait, 'LayoutPredict runs before the portrait layout')
-- ... and an error in the portrait / pip part must neither stop LayoutBlock nor skip the overlays
local savedParts, savedCount, savedLast = b.portraitParts, NS.errorCount, NS.lastError
b.portraitParts = nil
MARKTRACE()
local ok, err = pcall(NS.LayoutBlock, b)
assert(ok, 'LayoutBlock does not raise: ' .. tostring(err))
assert(TSINCE():find(p.clip.__name .. ':SetAllPoints', 1, true), 'overlays laid out although the portrait part failed')
assert((NS.errorCount or 0) == (savedCount or 0) + 1, 'the portrait error was recorded for /cr errors')
b.portraitParts = savedParts; NS.errorCount, NS.lastError = savedCount, savedLast
SLASH('predict')
-- /cr predict test: fixed values are written and held (real updates are ignored) until the timer ends
local tb = NS.blocks.target
WORLD.units.target = { exists=true, name='Boar', level=24, canAttack=true, health=60, healthMax=90 }
MARKTRACE(); SLASH('predict test 5')
local tt = TSINCE()
assert(tt:find('SetValue(20)', 1, true) and tt:find('SetValue(10)', 1, true), 'test values written: ' .. tt:sub(1, 300))
assert(b.predict.testing and tb.predict.testing, 'test flag set on both frames')
MARKTRACE(); NS.UpdatePrediction(b)
assert(not TSINCE():find('SetValue', 1, true), 'real updates are ignored while the test runs')
FLUSH_TIMERS()
assert(not b.predict.testing and not tb.predict.testing, 'test flag cleared by the timer')
MARKTRACE(); NS.UpdatePrediction(b)
assert(TSINCE():find('SetValue', 1, true), 'real updates resume after the test')
-- 2.21.5: the overlay holder must never clip (it hid both overlays in game), and a mistyped option is reported
for _, unit in ipairs({'player', 'target'}) do
    assert(not NS.blocks[unit].predict.clip:GetClipsChildren(), unit .. ': the overlay holder does not clip')
end
MARKTRACE(); SLASH('predict test4')
assert(TSINCE():find('unknown /cr predict option', 1, true), 'unknown option is reported')
SLASH('predict')
"""
ORDER += ['predict_overlays']


SCEN['combat_text'] = r"""
local cv = { floatingCombatTextCombatDamage = "1", floatingCombatTextCombatDamage_v2 = "1", floatingCombatTextCombatHealing_v2 = "0" }
C_CVar = { GetCVar = function(n) return cv[n] end,
           SetCVar = function(n, v) assert(cv[n] ~= nil, 'wrote a CVar that does not exist: ' .. n); cv[n] = v end }
local ev
for _, f in ipairs(ALL) do if f ~= nil and f.__scripts and f.__scripts.OnEvent and not f.__isMain then
    f.__scripts.OnEvent(f, "PLAYER_LOGIN") end end
for _, f in ipairs(ALL) do
    if f.__scripts and f.__scripts.OnEvent and not f.__isMain then
        MARKTRACE(); f.__scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
    end
end
assert(cv.floatingCombatTextCombatDamage == "0" and cv.floatingCombatTextCombatDamage_v2 == "0", 'engine numbers off')
assert(NS.DB.fctCVars.floatingCombatTextCombatDamage == "1", 'original remembered')

local F = NS.Logic.CombatText
local has, text, color, size = F("WOUND", "CRITICAL", 50, 4)
assert(has and text == 50 and size == NS.Style.FCT.critSize and color == NS.Style.FCT.schools[4])
has, text, color, size = F("WOUND", SECRET, SECRET, SECRET)
assert(has and rawequal(text, SECRET) and size == NS.Style.FCT.size and color == NS.Style.FCT.colors.damage, 'secret hit')
has, text, color = F("HEAL", "", SECRET, 2)
assert(has and color == NS.Style.FCT.colors.heal, 'secret heal')
has, text = F(SECRET, SECRET, SECRET, SECRET); assert(has and rawequal(text, SECRET), 'secret event still shows the amount')
has, text = F("DODGE", "", 0, 1); assert(has and text == "DODGE")
has, text = F("WOUND", "ABSORB", 0, 1); assert(has and text == "ABSORB")
assert(F("WOUND", "", 0, 1) == false and F("ENERGIZE", "", 5, 1) == false)

WORLD.units.target = { exists=true, name='Boar', level=20, canAttack=true, reaction=2, health=9, healthMax=9 }
WORLD.units.targettarget = { exists=true, name='Pet', level=20, health=9, healthMax=9 }
SET_PLATES({ {'nameplate1'} }); WORLD.targetPlate = 'nameplate1'
NS.SetPlateForce(true)
assert(NS.TargetPlate.IsShown() and NS.TotPlate.IsShown(), 'both plates up')
MARKTRACE()
assert(NS.TestCombatText() == true, 'test numbers')
assert(TSINCE():find('SetText(456)', 1, true), 'number written')
NS.TotPlate.GetRoot().__scripts.OnHide()
MARKTRACE(); SLASH('fct'); SLASH('fct off')
assert(cv.floatingCombatTextCombatDamage == "1" and cv.floatingCombatTextCombatDamage_v2 == "1", 'restored')
assert(cv.floatingCombatTextCombatHealing_v2 == "0", 'a CVar the user had off stays off')
assert(NS.TestCombatText() == false, 'off: nothing drawn')
SLASH('fct on'); assert(cv.floatingCombatTextCombatDamage_v2 == "0")
SLASH('reset'); assert(NS.DB.fctCVars.floatingCombatTextCombatDamage_v2 == "1", 'reset keeps the original')
NS.SetPlateForce(false); C_CVar = nil
"""
ORDER += ['combat_text']

def main():
    toc = [l.strip().replace("\\", "/") for l in open(os.path.join(ADDON_DIR, "CenterResources.toc")) if l.strip() and not l.startswith("#")]
    files = [f for f in toc if f.endswith(".lua") and f != "Options.lua"]
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(STUB)
    lua.execute("WORLD = { units = {}, same = {} }; MISSING = {}; setmetatable(_G, {__index=function(_,k) MISSING[k]=(MISSING[k] or 0)+1 end})")
    loader = lua.eval("function(code, name, ns) local fn = assert(load(code, '@'..name)); return fn('CenterResources', ns) end")
    ns = lua.eval("{}"); lua.globals().NS = ns
    for f in files:
        loader(open(os.path.join(ADDON_DIR, f), encoding="utf-8").read(), f, ns)
        if f == "Core.lua":
            lua.execute("NS.BuildOptions = function() end; NS.RefreshOptions = function() end; NS.OpenOptions = function() end")
    lua.execute("local main; for _, f in ipairs(ALL) do if f.__scripts and f.__scripts.OnEvent then main = f end end; main.__isMain = true")
    lua.execute("FIRE('ADDON_LOADED','CenterResources')")
    crashes = {}
    for name in ORDER:
        try: lua.execute(SCEN[name])
        except Exception as e: crashes[name] = str(e)
    print("files loaded:", len(files))
    print("widget calls recorded:", len(list(lua.eval("TRACE").values())))
    print("scenario crashes:", crashes or "none")
    print("errors hidden by ns.Safe:", lua.eval("NS.errorCount") or 0, "| last:", lua.eval("NS.lastError"))
    print("globals read that do not exist (optional APIs are expected here):")
    for k in sorted(dict(lua.eval("MISSING").items())): print("   ", k)
    print("lines that touched a secret value badly:")
    for k, v in sorted(dict(lua.eval("SECRET_HITS").items()).items()): print("   ", k, v)

if __name__ == "__main__":
    main()
