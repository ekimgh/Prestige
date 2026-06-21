-- acore_world: our own custom Prestige NPC (entry 900100, not used by any
-- other custom content on this server). Reuses the real Chromie's
-- CreatureDisplayID (10008) for the model only - never touches the real
-- Chromie creature_template rows (entries 10667/26527/27856/etc).

DELETE FROM `creature_template` WHERE `entry` = 900100;
INSERT INTO `creature_template`
    (`entry`, `name`, `subname`, `minlevel`, `maxlevel`, `faction`, `npcflag`, `unit_class`, `unit_flags`, `RegenHealth`)
VALUES
    (900100, 'Prestige Chromie', 'Prestige', 1, 1, 35, 1, 1, 0, 0);

DELETE FROM `creature_template_model` WHERE `CreatureID` = 900100;
INSERT INTO `creature_template_model`
    (`CreatureID`, `Idx`, `CreatureDisplayID`, `DisplayScale`, `Probability`)
VALUES
    (900100, 0, 10008, 1, 1);

DELETE FROM `npc_text` WHERE `ID` = 900100;
INSERT INTO `npc_text` (`ID`, `text0_0`) VALUES
(900100, 'Greetings traveler,\n\nPrestiging resets your character to level 1 (55 for Death Knights) in exchange for additional rewards.\n\nEquipped gear is mailed back to you; learned spells, action bars, quest progress, and any tamed pet are reset.');
