/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptTables.inc — Return to Castle Wolfenstein's script tables, as
 * iortcw has them (GPL-3.0): the events and actions each parser knows, in
 * the engine's order, each action with its function's header comment (its
 * syntax and what it does); the AI attributes and the state names.
 * Generated from iortcw's SP and MP game code; edit scripts/gen-wolf-script-tables.py, not this.
 * Included by UDWolfScriptLanguage.m alone.
 */

typedef struct UDWolfScriptRow {
    NSString *__unsafe_unretained name;
    NSString *__unsafe_unretained syntax;
    NSString *__unsafe_unretained summary;
} UDWolfScriptRow;

// ai_cast_script.c, scriptEvents
static const UDWolfScriptRow UDAIEvents[] = {
    { @"spawn", @"", @"called as each character is spawned into the game" },
    { @"playerstart", @"", @"called when player hits 'start' button" },
    { @"enemysight", @"", @"enemy has been sighted for the first time (once only)" },
    { @"sight", @"", @"non-enemy has been sighted for the first time (once only)" },
    { @"enemydead", @"", @"our enemy is now dead" },
    { @"trigger", @"", @"something has triggered us (always followed by an identifier)" },
    { @"pain", @"", @"we've been hurt" },
    { @"death", @"", @"RIP" },
    { @"activate", @"", @"\"param\" has just activated us" },
    { @"enemysightcorpse", @"", @"sighted the given enemy as a corpse, for the first time" },
    { @"friendlysightcorpse", @"", @"sighted a friendly as a corpse for the first time" },
    { @"avoiddanger", @"", @"we are avoiding something dangerous" },
    { @"blocked", @"", @"blocked by someone else" },
    { @"statechange", @"", @"changing aistates" },
    { @"bulletimpact", @"", @"" },
    { @"inspectbodystart", @"", @"starting to travel to body for inspection" },
    { @"inspectbodyend", @"", @"reached body for inspection" },
    { @"inspectsoundstart", @"", @"reached sound for inspection" },
    { @"inspectsoundend", @"", @"reached sound for inspection" },
    { @"attacksound", @"", @"play a custom attack sound, and/or deny playing the default sound" },
    { @"fakedeath", @"", @"" },
    { @"bulletimpactsound", @"", @"" },
    { @"inspectfriendlycombatstart", @"", @"" },
    { @"painenemy", @"", @"" },
    { @"forced_mg42_unmount", @"", @"" },
};

// ai_cast_script.c, scriptActions; ai_cast_script_actions.c
static const UDWolfScriptRow UDAIActions[] = {
    { @"gotomarker", @"gotomarker <targetname> [firetarget [noattack]] [nostop] OR runtomarker <targetname> [firetarget [noattack]] [nostop]", @"" },
    { @"runtomarker", @"gotomarker <targetname> [firetarget [noattack]] [nostop] OR runtomarker <targetname> [firetarget [noattack]] [nostop]", @"" },
    { @"walktomarker", @"walktomarker <targetname> [firetarget [noattack]] [nostop]", @"" },
    { @"crouchtomarker", @"crouchtomarker <targetname> [firetarget [noattack]] [nostop]", @"" },
    { @"gotocast", @"gotocast <ainame> [firetarget [noattack]] OR runtocast <ainame> [firetarget [noattack]]", @"" },
    { @"runtocast", @"gotocast <ainame> [firetarget [noattack]] OR runtocast <ainame> [firetarget [noattack]]", @"" },
    { @"walktocast", @"walktocast <ainame> [firetarget [noattack]]", @"" },
    { @"crouchtocast", @"crouchtocast <ainame> [firetarget [noattack]]", @"" },
    { @"followcast", @"followcast <ainame>", @"" },
    { @"playsound", @"playsound <soundname OR scriptname>", @"Currently only allows playing on the VOICE channel, unless you use a sound script (yay)" },
    { @"playanim", @"playanim <animation> [legs/torso/both] [HOLDFRAME] [numLoops/FOREVER] [target]", @"NOTE: any new animations that are needed by the scripting system, will need to be added here" },
    { @"clearanim", @"", @"stops any animation that is currently playing" },
    { @"wait", @"wait <duration/FOREVER> [moverange] [facetarget]", @"moverange defaults to 200, allows some monouverability to avoid fire or attack" },
    { @"abort_if_loadgame", @"", @"----(SA)	added" },
    { @"trigger", @"trigger <ainame> <trigger>", @"Calls the specified trigger for the given ai character" },
    { @"setammo", @"setammo <pickupname> <count>", @"" },
    { @"setclip", @"setclip <weapon name> <count>", @"----(SA)	added" },
    { @"selectweapon", @"selectweapon <pickupname>", @"" },
    { @"noattack", @"noattack <duration>", @"" },
    { @"suggestweapon", @"", @"----(SA)	added" },
    { @"attack", @"attack [ainame]", @"Resumes attacking after a noattack was issued if ainame is given, we will attack only that entity as long as they are alive" },
    { @"givearmor", @"givearmor <pickupname> / givearmor <type> <amount>", @"will probably be more like:" },
    { @"setarmor", @"", @"----(SA)	added" },
    { @"giveinventory", @"", @"" },
    { @"giveweapon", @"giveweapon <pickupname>", @"" },
    { @"takeweapon", @"takeweapon <pickupname>", @"" },
    { @"movetype", @"movetype <walk/run/crouch/default>", @"Sets this character's movement type, will exist until another movetype command is called" },
    { @"alertentity", @"alertentity <targetname>", @"" },
    { @"savegame", @"savegame", @"NOTE: only use this command in \"player\" scripts, not for AI" },
    { @"fireattarget", @"fireattarget <targetname> [duration]", @"" },
    { @"godmode", @"godmode <on/off>", @"" },
    { @"accum", @"accum <buffer_index> <command> <paramater>", @"Commands: accum <n> inc <m> accum <n> abort_if_less_than <m> accum <n> abort_if_greater_than <m> accum <n> abort_if_not_equal <m> accum <n> abort_if_equal <m> accum <n> set <m> accum <n> random <m> accum <n> bitset <m> accum <n> bitreset <m> accum <n> abort_if_bitset <m> accum <n> abort_if_not_bitset <m>" },
    { @"spawncast", @"spawncast <classname> <targetname> <ainame>", @"<targetname> is the entity marker which has the position and angles of where we want the new cast AI to spawn" },
    { @"missionfailed", @"missionfailed  <time>", @"" },
    { @"missionsuccess", @"objectivemet <num_objective>", @"also (for backwards compaiblity): missionsuccess <num_objective> [nodisplay]" },
    { @"objectivemet", @"objectivemet <num_objective>", @"also (for backwards compaiblity): missionsuccess <num_objective> [nodisplay]" },
    { @"objectivesneeded", @"objectivesneeded <num_objectives>", @"" },
    { @"noaidamage", @"noaidamage <on/off>", @"" },
    { @"print", @"print <text>", @"Mostly for debugging purposes" },
    { @"facetargetangles", @"facetargetangles <targetname>", @"The AI will face the same direction that the target entity is facing" },
    { @"resetscript", @"", @"causes any currently running scripts to abort, in favour of the current script" },
    { @"mount", @"mount <targetname>", @"Used to an AI to mount the MG42" },
    { @"unmount", @"unmount", @"Stop using their current mounted entity" },
    { @"savepersistant", @"savepersistant <next_mapname>", @"Saves out the data that should be retained between certain levels. Not calling this routine before changing levels, is the equivalent of resetting the player's inventory/health/etc. The <next_mapname> is used to identify the next map we don't accidentally read in persistant data that was intended for a different map." },
    { @"changelevel", @"changelevel <mapname> [exitTime] <persistent> <silent>", @"Issues an spdevmap/spmap to the console. Optionally add \"persistent\" if you want the player to keep their inventory through the transition. \"silent\" if you want it to not play the mission success music" },
    { @"endgame", @"", @"----(SA)	added" },
    { @"teleport", @"", @"----(SA)	added" },
    { @"foundsecret", @"", @"" },
    { @"nosight", @"nosight <duration>", @"" },
    { @"sight", @"sight", @"" },
    { @"noavoid", @"noavoid", @"" },
    { @"avoid", @"avoid", @"" },
    { @"attrib", @"attrib <attribute> <value>", @"" },
    { @"denyactivate", @"deny", @"" },
    { @"lightningdamage", @"", @"" },
    { @"deny", @"deny", @"" },
    { @"headlook", @"", @"" },
    { @"backupscript", @"", @"backs up the current state of the scripting, so we can restore it later and resume were we left off (useful if player gets in our way)" },
    { @"restorescript", @"", @"restores the state of the scripting to the previous backup" },
    { @"statetype", @"", @"set the current state for this character" },
    { @"knockback", @"knockback [ON/OFF]", @"" },
    { @"zoom", @"zoom [ON/OFF]", @"" },
    { @"parachute", @"parachute [ON/OFF]", @"" },
    { @"cigarette", @"", @"----(SA)	added" },
    { @"startcam", @"startcam <camera filename>", @"" },
    { @"startcamblack", @"", @"" },
    { @"stopcam", @"", @"----(SA)	added" },
    { @"entityscriptname", @"", @"" },
    { @"aiscriptname", @"", @"" },
    { @"sethealth", @"", @"" },
    { @"notarget", @"notarget ON/OFF", @"" },
    { @"cvar", @"", @"" },
    { @"mu_start", @"", @"(char *new_music, int time)	// time to fade in" },
    { @"mu_play", @"", @"(char *new_music)" },
    { @"mu_stop", @"", @"(int time)	// time to fadeout" },
    { @"mu_fade", @"", @"(float target_volume, int time)	// time to fade to target" },
    { @"mu_queue", @"", @"(char *new_music)	// music that will start when previous fades to 0" },
    { @"explicit_routing", @"explicit_routing <on/off>", @"" },
    { @"lockplayer", @"lockplayer <ON/OFF>", @"" },
    { @"anim_condition", @"anim_condition <condition> <string>", @"" },
    { @"pushaway", @"pushaway <ainame>", @"" },
    { @"catchfire", @"", @"" },
};

// SP g_script.c, gScriptEvents
static const UDWolfScriptRow UDEntityEventsSP[] = {
    { @"spawn", @"", @"called as each character is spawned into the game" },
    { @"trigger", @"", @"something has triggered us (always followed by an identifier)" },
    { @"pain", @"", @"we've been hurt" },
    { @"death", @"", @"RIP" },
    { @"activate", @"", @"something has triggered us (always followed by an identifier)" },
    { @"stopcam", @"", @"" },
};

// SP g_script.c, gScriptActions; g_script_actions.c
static const UDWolfScriptRow UDEntityActionsSP[] = {
    { @"gotomarker", @"gotomarker <targetname> <speed> [accel/deccel] [turntotarget] [wait]", @"NOTE: speed may be modified to round the duration to the next 50ms for smooth transitions" },
    { @"playsound", @"playsound <soundname OR scriptname> [LOOPING]", @"Currently only allows playing on the VOICE channel, unless you use a sound script. Use the optional LOOPING paramater to attach the sound to the entities looping channel." },
    { @"playanim", @"playanim <startframe> <endframe> [looping <FOREVER/duration>] [rate <FPS>]", @"NOTE: all source animations must be at 20fps" },
    { @"wait", @"wait <duration>", @"" },
    { @"trigger", @"trigger <aiName/scriptName> <trigger>", @"Calls the specified trigger for the given ai character or script entity" },
    { @"alertentity", @"alertentity <targetname>", @"" },
    { @"accum", @"accum <buffer_index> <command> <paramater>", @"Commands: accum <n> inc <m> accum <n> abort_if_less_than <m> accum <n> abort_if_greater_than <m> accum <n> abort_if_not_equal <m> accum <n> abort_if_equal <m> accum <n> set <m> accum <n> random <m> accum <n> bitset <m> accum <n> bitreset <m> accum <n> abort_if_bitset <m> accum <n> abort_if_not_bitset <m>" },
    { @"missionfailed", @"missionfailed", @"" },
    { @"missionsuccess", @"missionsuccess <mission_level>", @"" },
    { @"print", @"print <text>", @"Mostly for debugging purposes" },
    { @"faceangles", @"faceangles <pitch> <yaw> <roll> <duration/GOTOTIME> [ACCEL/DECCEL]", @"The entity will face the given angles, taking <duration> to get there. If the GOTOTIME is given instead of a timed duration, the duration calculated from the last gotomarker command will be used instead." },
    { @"resetscript", @"", @"causes any currently running scripts to abort, in favour of the current script" },
    { @"attachtotag", @"attachtotag <targetname/scriptname> <tagname>", @"connect this entity onto the tag of another entity" },
    { @"halt", @"halt", @"Stop moving." },
    { @"stopsound", @"stopsound", @"Stops any looping sounds for this entity." },
    { @"startcam", @"startcam<black> <camera filename>", @"" },
    { @"startcamblack", @"", @"" },
    { @"entityscriptname", @"", @"" },
    { @"aiscriptname", @"", @"" },
    { @"wm_mapdescription", @"wm_mapdescription <\"long description of map in quotes\">", @"" },
    { @"wm_axis_respawntime", @"wm_axis_respawntime <seconds>", @"" },
    { @"wm_allied_respawntime", @"wm_allied_respawntime <seconds>", @"" },
    { @"wm_number_of_objectives", @"wm_number_of_objectives <number>", @"" },
    { @"wm_objective_axis_desc", @"wm_objective_axis_desc <objective_number \"Description in quotes\">", @"" },
    { @"wm_objective_allied_desc", @"wm_objective_allied_desc <objective_number \"Description in quotes\">", @"" },
    { @"wm_setwinner", @"wm_setwinner <team>", @"team: 0==AXIS, 1==ALLIED" },
    { @"wm_set_objective_status", @"wm_set_objective_status <status>", @"status: -1==neutral, 0==held by axis, 1==held by allies" },
    { @"wm_announce", @"wm_announce <\"text to send to all clients\">", @"" },
    { @"wm_endround", @"wm_endround <>", @"" },
    { @"wm_set_round_timelimit", @"wm_set_round_timelimit <number>", @"" },
    { @"backupscript", @"", @"backs up the current state of the scripting, so we can restore it later and resume were we left off (useful if player gets in our way)" },
    { @"restorescript", @"", @"restores the state of the scripting to the previous backup" },
    { @"sethealth", @"", @"" },
    { @"mu_start", @"", @"(char *new_music, int time)		// time to fadeup" },
    { @"mu_play", @"", @"(char *music)" },
    { @"mu_stop", @"", @"(int time)						// time to fadeout" },
    { @"mu_fade", @"", @"(float target_volume, int time)	// time to fade to target" },
    { @"mu_queue", @"", @"(char *new_music)				// music that will start when previous fades to 0" },
};

// MP g_script.c, gScriptEvents
static const UDWolfScriptRow UDEntityEventsMP[] = {
    { @"spawn", @"", @"called as each character is spawned into the game" },
    { @"trigger", @"", @"something has triggered us (always followed by an identifier)" },
    { @"pain", @"", @"we've been hurt" },
    { @"death", @"", @"RIP" },
    { @"activate", @"", @"something has triggered us (always followed by an identifier)" },
    { @"stopcam", @"", @"" },
};

// MP g_script.c, gScriptActions; g_script_actions.c
static const UDWolfScriptRow UDEntityActionsMP[] = {
    { @"gotomarker", @"gotomarker <targetname> <speed> [accel/deccel] [turntotarget] [wait]", @"NOTE: speed may be modified to round the duration to the next 50ms for smooth transitions" },
    { @"playsound", @"playsound <soundname OR scriptname> [LOOPING]", @"Currently only allows playing on the VOICE channel, unless you use a sound script. Use the optional LOOPING paramater to attach the sound to the entities looping channel." },
    { @"playanim", @"playanim <startframe> <endframe> [looping <FOREVER/duration>] [rate <FPS>]", @"NOTE: all source animations must be at 20fps" },
    { @"wait", @"wait <duration>", @"" },
    { @"trigger", @"trigger <aiName/scriptName> <trigger>", @"Calls the specified trigger for the given ai character or script entity" },
    { @"alertentity", @"alertentity <targetname>", @"Arnout: modified to target multiple entities with the same targetname" },
    { @"accum", @"accum <buffer_index> <command> <paramater>", @"Commands: accum <n> inc <m> accum <n> abort_if_less_than <m> accum <n> abort_if_greater_than <m> accum <n> abort_if_not_equal <m> accum <n> abort_if_equal <m> accum <n> set <m> accum <n> random <m> accum <n> bitset <m> accum <n> bitreset <m> accum <n> abort_if_bitset <m> accum <n> abort_if_not_bitset <m>" },
    { @"missionfailed", @"missionfailed", @"" },
    { @"missionsuccess", @"missionsuccess <mission_level>", @"" },
    { @"print", @"print <text>", @"Mostly for debugging purposes" },
    { @"faceangles", @"faceangles <pitch> <yaw> <roll> <duration/GOTOTIME> [ACCEL/DECCEL]", @"The entity will face the given angles, taking <duration> to get their. If the GOTOTIME is given instead of a timed duration, the duration calculated from the last gotomarker command will be used instead." },
    { @"resetscript", @"", @"causes any currently running scripts to abort, in favour of the current script" },
    { @"attachtotag", @"attachtotag <targetname/scriptname> <tagname>", @"connect this entity onto the tag of another entity" },
    { @"halt", @"halt", @"Stop moving." },
    { @"stopsound", @"stopsound", @"Stops any looping sounds for this entity." },
    { @"entityscriptname", @"", @"" },
    { @"aiscriptname", @"", @"" },
    { @"wm_mapdescription", @"wm_mapdescription <\"long description of map in quotes\">", @"" },
    { @"wm_axis_respawntime", @"wm_axis_respawntime <seconds>", @"" },
    { @"wm_allied_respawntime", @"wm_allied_respawntime <seconds>", @"" },
    { @"wm_number_of_objectives", @"wm_number_of_objectives <number>", @"" },
    { @"wm_objective_axis_desc", @"wm_objective_axis_desc <objective_number \"Description in quotes\">", @"" },
    { @"wm_objective_short_axis_desc", @"wm_objective_short_axis_desc <objective_number \"Description in quotes\">", @"NERVE - SMF - this is the short, one-line description shown in scoreboard" },
    { @"wm_objective_allied_desc", @"wm_objective_allied_desc <objective_number \"Description in quotes\">", @"" },
    { @"wm_objective_short_allied_desc", @"wm_objective_short_allied_desc <objective_number \"Description in quotes\">", @"NERVE - SMF - this is the short, one-line description shown in scoreboard" },
    { @"wm_objective_image", @"wm_objective_image <objective_number> <shadername>", @"" },
    { @"wm_setwinner", @"wm_setwinner <team>", @"team: 0==AXIS, 1==ALLIED" },
    { @"wm_set_objective_status", @"wm_set_objective_status <status>", @"status: -1==neutral, 0==held by axis, 1==held by allies" },
    { @"wm_set_defending_team", @"wm_set_objective_status <status>", @"status: 0==axis, 1==allies NERVE - SMF - sets defending team for stopwatch mode" },
    { @"wm_announce", @"wm_announce <\"text to send to all clients\">", @"" },
    { @"wm_endround", @"wm_endround <>", @"" },
    { @"wm_set_round_timelimit", @"wm_set_round_timelimit <number>", @"" },
    { @"wm_overview_image", @"wm_mapdescription <shadername>", @"NERVE - SMF" },
    { @"remove", @"remove", @"" },
};

// ai_cast.c, castAttributeStrings
static NSString *const UDAIAttributes[] = { @"RUNNING_SPEED", @"WALKING_SPEED", @"CROUCHING_SPEED", @"FOV", @"YAW_SPEED", @"LEADER", @"AIM_SKILL", @"AIM_ACCURACY", @"ATTACK_SKILL", @"REACTION_TIME", @"ATTACK_CROUCH", @"IDLE_CROUCH", @"AGGRESSION", @"TACTICAL", @"CAMPER", @"ALERTNESS", @"STARTING_HEALTH", @"HEARING_SCALE", @"HEARING_SCALE_NOT_PVS", @"INNER_DETECTION_RADIUS", @"PAIN_THRESHOLD_SCALE" };

// bg_animation.c, animStateStr
static NSString *const UDAnimStates[] = { @"RELAXED", @"QUERY", @"ALERT", @"COMBAT" };

#define UDAIEventsCount (sizeof UDAIEvents / sizeof UDAIEvents[0])
#define UDAIActionsCount (sizeof UDAIActions / sizeof UDAIActions[0])
#define UDEntityEventsSPCount (sizeof UDEntityEventsSP / sizeof UDEntityEventsSP[0])
#define UDEntityActionsSPCount (sizeof UDEntityActionsSP / sizeof UDEntityActionsSP[0])
#define UDEntityEventsMPCount (sizeof UDEntityEventsMP / sizeof UDEntityEventsMP[0])
#define UDEntityActionsMPCount (sizeof UDEntityActionsMP / sizeof UDEntityActionsMP[0])
#define UDAIAttributesCount (sizeof UDAIAttributes / sizeof UDAIAttributes[0])
#define UDAnimStatesCount (sizeof UDAnimStates / sizeof UDAnimStates[0])
