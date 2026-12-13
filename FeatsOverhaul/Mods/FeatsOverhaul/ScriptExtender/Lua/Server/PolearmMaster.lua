local H = Ext.Require("HelperFunctions.lua")

-- =========== Helper functions ===========

---@param weapon string
local function isPolearm(weapon)
    return Osi.IsEquipmentWithProficiency(weapon, "Glaives") == 1
        or Osi.IsEquipmentWithProficiency(weapon, "Halberds") == 1
        or Osi.IsEquipmentWithProficiency(weapon, "Javelins") == 1
        or Osi.IsEquipmentWithProficiency(weapon, "Pikes") == 1
        or Osi.IsEquipmentWithProficiency(weapon, "Quarterstaffs") == 1
        or Osi.IsEquipmentWithProficiency(weapon, "Spears") == 1
        or Osi.IsEquipmentWithProficiency(weapon, "Tridents") == 1
end

local function isVersatile(weapon)
    return (H.GetEntity(weapon).Weapon.WeaponProperties & 2048 > 0)
end

-- =========== Applying and removing CHT_REACH_OVERWRITE status ===========

-- Applying CHT_REACH_OVERWRITE
Ext.Osiris.RegisterListener("Equipped", 2, "after", function(item, character)
    -- Listening for when a character without the PAM feat equips an item with the CHT_REACH_OVERWRITE status
    if Osi.HasActiveStatus(item, "CHT_REACH_OVERWRITE") == 1 and Osi.HasPassive(character, "PolearmMaster_AttackOfOpportunity") == 0 then
        Osi.RemoveStatus(item, "CHT_REACH_OVERWRITE")
    end
    -- Listening for when an off-hand melee slot is equipped on a character who already has a weapon with the CHT_REACH_OVERWRITE status active
    -- Osi.GetEquipmentSlotForItem() returns the slot an item naturally fits, so an off-hand dagger shows 3 and only shields show 4, so it now compares against the item actually in the off-hand. The event passes the item as "<template>_<GUID>" but GetEquippedItem() returns the bare GUID.
    -- if Osi.GetEquipmentSlotForItem(item) == 4 then
    if string.sub(item, -36) == Osi.GetEquippedItem(character, "Melee Offhand Weapon") then
        local mainHandWeapon = Osi.GetEquippedItem(character, "Melee Main Weapon")
        -- if Osi.HasActiveStatus(mainHandWeapon, "CHT_REACH_OVERWRITE") == 1 then
        if mainHandWeapon and Osi.HasActiveStatus(mainHandWeapon, "CHT_REACH_OVERWRITE") == 1 then
            Osi.RemoveStatus(mainHandWeapon, "CHT_REACH_OVERWRITE")
        end
    end
end)

-- Removing CHT_REACH_OVERWRITE
Ext.Osiris.RegisterListener("Unequipped", 2, "after", function(item, character)
    -- Listening for when a weapon with the CHT_REACH_OVERWRITE status is unequipped
    if Osi.HasActiveStatus(item, "CHT_REACH_OVERWRITE") == 1 then
        Osi.RemoveStatus(item, "CHT_REACH_OVERWRITE")
    end
    -- Listening for when an off-hand melee slot is unequipped when the character has the PAM feat and their main-hand weapon is eligible for the Reach status
    -- Osi.GetEquipmentSlotForItem(item) == 4
    if not Osi.GetEquippedItem(character, "Melee Offhand Weapon") and (Osi.IsWeapon(item) == 1 or Osi.IsEquipmentWithProficiency(item, "Shields") == 1) then
        local mainHandWeapon = Osi.GetEquippedItem(character, "Melee Main Weapon")
        if mainHandWeapon and Osi.HasPassive(character, "PolearmMaster_AttackOfOpportunity") == 1 and isPolearm(mainHandWeapon) and isVersatile(mainHandWeapon) then
            Osi.ApplyStatus(mainHandWeapon, "CHT_REACH_OVERWRITE", -1, 0, character)
        end
    end
end)

-- =========== Vars ===========
-- Weapons with the override are now stored in a mod variable and the range is re-applied on SessionLoaded.

Ext.Vars.RegisterModVariable(ModuleUUID, "PolearmReachWeapons", { Server = true, Client = false, SyncToClient = false, Persistent = true })

-- Stored as { [weapon] = true }
local function trackReachWeapon(weapon, tracked)
    local vars = Ext.Vars.GetModVariables(ModuleUUID)
    local weapons = vars.PolearmReachWeapons or {}
    if weapons[weapon] == tracked then
        return
    end
    weapons[weapon] = tracked
    vars.PolearmReachWeapons = weapons
end

-- =========== Dynamically adjusting weapon range when CHT_REACH_OVERWRITE status is applied ===========

Ext.Osiris.RegisterListener("StatusApplied", 4, "after",
    function(weapon, status, causee, storyId)
        if (status ~= "CHT_REACH_OVERWRITE") then
            return
        end
        local entity = H.GetEntity(weapon)
        -- If there's no entity found, or no weapon property, do nothing
        if not entity or not entity.Weapon then
            return
        end
        -- Update the WeaponRange property.
        -- Note: Stats use hundreds e.g. 150, but calculated on entity it ends up as 1.50
        local oldRange = entity.Weapon.WeaponRange
        entity.Weapon.WeaponRange = tonumber(Ext.Stats.Get("WPN_Pike").WeaponRange) / 100
        entity:Replicate("Weapon") -- Update/sync clients
        trackReachWeapon(weapon, true)
        -- -- Debugging
        -- local displayName = H.GetDisplayName(weapon)
        -- _P(string.format("[FeatsOverhaul] '%s' Applied =>", status))
        -- _P(string.format("| Weapon: '%s' (%s)", displayName, weapon))
        -- _P(string.format("| WeaponRange: %s -> %s", oldRange, string.format("%.2f", entity["Weapon"]["WeaponRange"])))
    end)

Ext.Osiris.RegisterListener("StatusRemoved", 4, "after",
    function(weapon, status, causee, storyId)
        -- If it's not the relevant status, do nothing
        if (status ~= "CHT_REACH_OVERWRITE") then
            return
        end
        trackReachWeapon(weapon, nil)
        local entity = H.GetEntity(weapon)
        -- If there's no entity found, or no weapon property, do nothing
        if not entity or not entity.Weapon then
            return
        end
        -- read StatsId after the nil-check, not before, or a missing entity errors here
        local entityStatsId = entity.Data.StatsId
        -- Update the WeaponRange property.
        -- Note: Stats use hundreds e.g. 150, but calculated on entity it ends up as 1.50
        local oldRange = entity.Weapon.WeaponRange
        entity.Weapon.WeaponRange = tonumber(Ext.Stats.Get(entityStatsId).WeaponRange) / 100
        entity:Replicate("Weapon") -- Update/sync clients
        -- -- Debugging
        -- local displayName = H.GetDisplayName(weapon)
        -- _P(string.format("[FeatsOverhaul] '%s' Removed =>", status))
        -- _P(string.format("| Weapon: '%s' (%s)", displayName, weapon))
        -- _P(string.format("| WeaponRange: %s -> %s", oldRange, string.format("%.2f", entity["Weapon"]["WeaponRange"])))
    end)

-- Re-applying the WeaponRange on load, as entity edits aren't saved
Ext.Events.SessionLoaded:Subscribe(function()
    for weapon in pairs(Ext.Vars.GetModVariables(ModuleUUID).PolearmReachWeapons or {}) do
        local entity = H.GetEntity(weapon)
        if entity and entity.Weapon then
            entity.Weapon.WeaponRange = tonumber(Ext.Stats.Get("WPN_Pike").WeaponRange) / 100
            entity:Replicate("Weapon") -- Update/sync clients
        end
    end
end)

-- @alias EQUIPMENTSLOT
-- | `0` # Helmet
-- | `1` # Breast
-- | `2` # Cloak
-- | `3` # MeleeMainHand
-- | `4` # MeleeOffHand
-- | `5` # RangedMainHand
-- | `6` # RangedOffHand
-- | `7` # Ring
-- | `8` # Underwear
-- | `9` # Boots
-- | `10` # Gloves
-- | `11` # Amulet
-- | `12` # Ring2
-- | `13` # Wings
-- | `14` # Horns
-- | `15` # Overhead
-- | `16` # MusicalInstrument
-- | `17` # VanityBody
-- | `18` # VanityBoots
