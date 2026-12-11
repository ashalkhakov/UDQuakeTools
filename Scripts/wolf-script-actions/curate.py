"""Build Scripts/wolf-script-actions.json: Return to Castle Wolfenstein's
script actions' params.

draft.json is the first reading of iortcw's action functions
(ai_cast_script_actions.c, SP and MP g_script_actions.c): each action's
params, their kinds and words, the messages its G_Error and G_Printf give.
The fixes below correct it, action by action, where the source says
otherwise; each message here was checked against the source word for word.
Change a param here (or the JSON it writes) and regenerate the tables:

    python3 Scripts/wolf-script-actions/curate.py
    python3 Scripts/gen-wolf-script-tables.py <iortcw> > Sources/Libraries/UDWolfScripts/UDWolfScriptTables.inc
"""
import json, copy, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
d = json.load(open(os.path.join(HERE, 'draft.json')))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'wolf-script-actions.json')

def F(msg): return {'message': msg, 'fatal': True}
def W(msg): return {'message': msg, 'fatal': False}
IGNORED = 'ignored'

def param(name, kind, words=(), optional=False, rest=False, note='', missing=None, unknown=None, rng=None, classname=None, anywhere=False):
    p = {'name': name, 'kind': kind, 'words': list(words), 'optional': optional}
    if rest: p['rest'] = True
    if anywhere: p['anywhere'] = True
    if note: p['note'] = note
    if missing: p['missing'] = missing
    if unknown: p['unknown'] = unknown
    if rng: p['range'] = rng
    if classname: p['classname'] = classname
    return p

def keep(game, action):
    """The draft's params, the kind names normalized, its missing messages as fatal."""
    r = next(x for x in d[game] if x['action'] == action)
    out = []
    for p in r['params']:
        q = param(p['name'], p['kind'], p['words'], p['optional'], p.get('rest', False), p.get('note', ''))
        if 'missing' in p: q['missing'] = F(p['missing'])
        out.append(q)
    return out

ON_OFF = ['on', 'off']
ACCUM = ['inc', 'abort_if_less_than', 'abort_if_greater_than', 'abort_if_not_equal', 'abort_if_equal', 'bitset', 'bitreset',
         'abort_if_bitset', 'abort_if_not_bitset', 'set', 'random']

# ---------------------------------------------------------------- the AI's
AI = {}
AI['gotomarker'] = [
    param('targetname', 'marker', classname='ai_marker', missing=F('AI Scripting: gotomarker must have an targetname'),
          unknown=F('AI Scripting: gotomarker can\'t find ai_marker with "targetname" = "%s"'),
          note='An ai_marker entity\'s targetname.'),
    param('firetarget', 'target', ['nostop'], optional=True, unknown=F('AI Scripting: gotomarker cannot find targetname "%s"'),
          note='What to fire at on the way: an entity\'s targetname, else an AI\'s ainame.'),
    param('noattack', 'word', ['noattack'], optional=True, note='Read after a firetarget: aim at it without firing.'),
    param('nostop', 'word', ['nostop'], optional=True, anywhere=True, note='Anywhere after the marker: no slowing down to stop at it.'),
]
for a in ('runtomarker', 'walktomarker', 'crouchtomarker'): AI[a] = AI['gotomarker']
AI['gotocast'] = [
    param('ainame', 'cast', missing=F('AI Scripting: gotocast must have an ainame'),
          unknown=F('AI Scripting: gotocast can\'t find AI cast with "ainame" = "%s"')),
    param('firetarget', 'target', optional=True, unknown=F('AI Scripting: gotocast cannot find targetname "%s"')),
    param('noattack', 'word', ['noattack'], optional=True),
]
for a in ('runtocast', 'walktocast', 'crouchtocast'): AI[a] = AI['gotocast']
AI['followcast'] = [param('ainame', 'cast', rest=True, unknown=F('AI Scripting: followcast can\'t find AI cast with "ainame" = "%s"'))]
AI['playsound'] = [param('sound', 'sound', rest=True, missing=F('AI Scripting: syntax error\n\nplaysound <soundname OR scriptname>'))]
AI['playanim'] = [
    param('animation', 'animation', missing=F('AI Scripting: syntax error\n\nplayanim <animation> <legs/torso/both>'),
          unknown=F("BG_AnimationIndexForString: unknown index '%s' for model '%s'"),
          note='One of the character\'s model\'s animations (its wolfanim.cfg).'),
    param('bodypart', 'word', ['legs', 'torso', 'both'], missing=F('AI Scripting: syntax error\n\nplayanim <animation> <legs/torso/both>'),
          unknown=F("BG_IndexForString: unknown token '%s'")),
    param('holdframe', 'word', ['holdframe'], optional=True, note='Hold the last frame until the next command.'),
    param('numloops', 'int', ['forever'], optional=True, note='How many times, or forever; a word that is no number is the target.'),
    param('target', 'target', optional=True, unknown=F('AI Scripting: playanim cannot find targetname "%s"'),
          note='What to face while it plays: an entity\'s targetname, else an AI\'s ainame.'),
]
AI['wait'] = [
    param('duration', 'duration', ['forever'], missing=F('AI Scripting: wait must have a duration')),
    param('moverange', 'float', optional=True, note='How far it may move while it waits; a word starting with a letter is the facetarget.'),
    param('facetarget', 'target', optional=True, unknown=F('AI Scripting: wait cannot find targetname "%s"')),
]
AI['trigger'] = [
    param('name', 'scripted', missing=F('AI Scripting: trigger must have a name and an identifier'),
          unknown=W('AI Scripting: trigger can\'t find AI cast with "ainame" = "%s"'),
          note='An AI\'s ainame, else an entity\'s scriptname; the game skips the trigger when nothing has it.'),
    param('trigger', 'trigger', missing=F('AI Scripting: trigger must have a name and an identifier')),
]
STALL = 'The game waits here for good: no item has this name.'
AI['setammo'] = [param('item', 'item', missing=F('AI Scripting: setammo without ammo identifier'), unknown=W(STALL)),
                 param('count', 'int', missing=F('AI Scripting: setammo without ammo count'))]
AI['setclip'] = [param('weapon', 'item', missing=F('AI Scripting: setclip without weapon identifier'), unknown=W(STALL)),
                 param('count', 'int', missing=F('AI Scripting: setclip without ammo count'))]
AI['selectweapon'] = [param('weapon', 'item', rest=True, unknown=F('AI Scripting: selectweapon: unknown weapon "%s"'))]
AI['suggestweapon'] = [param('weapon', 'item', rest=True, unknown=F('AI Scripting: suggestweapon: unknown weapon "%s"'))]
AI['noattack'] = [param('duration', 'duration', rest=True, missing=F('AI Scripting: syntax error\n\nnoattack <duration>'))]
AI['attack'] = [param('ainame', 'cast', optional=True, rest=True, unknown=F('AI Scripting: "attack" command unable to find aiName "%s"'))]
AI['givearmor'] = [param('item', 'item', rest=True, missing=F('AI Scripting: givearmor %s, unknown item'), unknown=F('AI Scripting: givearmor %s, unknown item'))]
AI['setarmor'] = [param('amount', 'int', rest=True, missing=F('AI Scripting: setarmor requires an armor value'))]
AI['giveinventory'] = [param('item', 'item', rest=True, missing=F('AI Scripting: giveinventory %s, unknown item'), unknown=F('AI Scripting: giveinventory %s, unknown item'))]
AI['giveweapon'] = [param('weapon', 'item', rest=True, unknown=F('AI Scripting: giveweapon %s, unknown weapon'),
                          note='Its classname: a pickup name of more than one word never works.')]
AI['takeweapon'] = [param('weapon', 'item', ['all'], rest=True, unknown=F('AI Scripting: takeweapon %s, unknown weapon'))]
AI['movetype'] = [param('type', 'word', ['walk', 'run', 'crouch', 'default'], unknown=IGNORED)]
AI['alertentity'] = [param('targetname', 'target', rest=True, note="An entity's targetname, else an AI character's ainame.",
                           missing=F('AI Scripting: alertentity without targetname'),
                           unknown=F('AI Scripting: alertentity cannot find targetname "%s"'))]
AI['savegame'] = [param('savename', 'any', optional=True)]
AI['fireattarget'] = [param('targetname', 'target', missing=F('AI Scripting: fireattarget without a targetname'),
                            unknown=F('AI Scripting: fireattarget cannot find targetname/aiName "%s"')),
                      param('duration', 'duration', optional=True)]
def onoff(action, words=ON_OFF, msg=None):
    m = F(msg or ('AI Scripting: %s requires an on/off specifier' % action))
    return [param('state', 'word', words, missing=m, unknown=m)]
AI['godmode'] = onoff('godmode')
AI['accum'] = [param('buffer', 'accum', missing=F('AI Scripting: accum without a buffer index'), rng=[None, 7],
                     unknown=F('AI Scripting: accum buffer is outside range (0 - %i)')),
               param('command', 'word', ACCUM, missing=F('AI Scripting: accum without a command'), unknown=F('AI Scripting: accum %s: unknown command')),
               param('value', 'int', missing=F('AI Scripting: accum %s requires a parameter'))]
AI['spawncast'] = []
AI['missionfailed'] = keep('ai', 'missionfailed')
AI['missionsuccess'] = [param('objective', 'int', missing=F('AI Scripting: missionsuccess requires a num_objective identifier')),
                        param('nodisplay', 'word', ['nodisplay'], optional=True, unknown=F('AI Scripting: missionsuccess with unknown parameter: %s'))]
AI['objectivemet'] = AI['missionsuccess']
AI['objectivesneeded'] = keep('ai', 'objectivesneeded')
AI['noaidamage'] = onoff('noaidamage')
AI['print'] = [param('text', 'text', rest=True, missing=F('AI Scripting: print requires some text'))]
for a in ('facetargetangles', 'mount'):
    AI[a] = [param('targetname', 'marker', rest=True, missing=F('AI Scripting: %s requires a targetname' % a),
                   unknown=F('AI Scripting: %s cannot find targetname "%%s"' % a))]
AI['savepersistant'] = [param('mapname', 'map', rest=True, note='The map the persistent data is saved for.')]
AI['changelevel'] = [param('mapname', 'map', ['gamefinished']), param('exittime', 'duration', optional=True),
                     param('persistent', 'word', ['persistent'], optional=True, anywhere=True),
                     param('silent', 'word', ['silent'], optional=True, anywhere=True)]
AI['teleport'] = [param('targetname', 'marker', rest=True, unknown=F("AI Scripting: couldn't find teleporter destination: '%s'"))]
AI['nosight'] = [param('duration', 'duration', rest=True, missing=F('AI Scripting: syntax error\n\nnosight <duration>'))]
AI['attrib'] = [param('attribute', 'attribute', missing=F('AI_Scripting: syntax: attrib <attribute> <value>'), unknown=IGNORED),
                param('value', 'float', missing=F('AI_Scripting: syntax: attrib <attribute> <value>'))]
AI['lightningdamage'] = [param('state', 'word', ['on'], note='Anything but on turns it off; with nothing, the game crashes.')]
for a in ('headlook', 'knockback', 'zoom', 'parachute', 'cigarette'):
    AI[a] = [param('state', 'word', ON_OFF, missing=F('AI_Scripting: syntax: %s <ON/OFF>' % a))]
AI['statetype'] = [param('state', 'word', ['alert', 'relaxed'], unknown=IGNORED)]
AI['startcam'] = [param('camera', 'camera', missing=F('G_ScriptAction_Cam: filename parameter required'))]
AI['startcamblack'] = AI['startcam']
AI['entityscriptname'] = [param('name', 'scriptfile', rest=True, note='The next load reads maps/<name>.script.')]
AI['aiscriptname'] = [param('name', 'scriptfile', rest=True, note='The next load reads maps/<name>.ai.')]
AI['sethealth'] = [param('health', 'int', rest=True, missing=F('AI Scripting: sethealth requires a health value'))]
AI['notarget'] = onoff('notarget', ['ON', 'OFF'], 'AI Scripting: notarget requires ON or OFF as parameter')
AI['cvar'] = keep('ai', 'cvar')
for a in ('mu_start', 'mu_play', 'mu_stop', 'mu_fade', 'mu_queue'): AI[a] = keep('ai', a)
AI['explicit_routing'] = onoff('explicit_routing')
AI['lockplayer'] = onoff('lockplayer')
AI['anim_condition'] = [param('condition', 'word', next(p for p in keep('ai', 'anim_condition') if p['name'] == 'condition')['words'],
                              missing=F('AI_Scripting: syntax: anim_condition <condition> <string>'), unknown=F("BG_IndexForString: unknown token '%s'")),
                        param('value', 'animvalue', missing=F('AI_Scripting: syntax: anim_condition <condition> <string>'),
                              unknown=F("BG_IndexForString: unknown token '%s'"), note="One of the condition's values.")]
AI['pushaway'] = [param('ainame', 'cast', rest=True, missing=F('AI_Scripting: syntax: pushaway <ainame>'),
                        unknown=F('AI_Scripting: pushaway: cannot find "%s"'))]
FAILS = {'spawncast': 'AI Scripting: spawncast is no longer functional. Use trigger_spawn instead.'}

# ---------------------------------------------------------------- the entities' (single player's, multiplayer's)
def entity(game):
    E = {}
    pre = 'G_Scripting: '
    E['gotomarker'] = [param('targetname', 'marker', missing=F(pre + 'gotomarker must have an targetname'),
                             unknown=F(pre + 'gotomarker can\'t find entity with "targetname" = "%s"')),
                       param('speed', 'float', missing=F(pre + 'gotomarker must have a speed')),
                       param('flags', 'word', ['accel', 'deccel', 'wait', 'turntotarget'], optional=True, rest=True, unknown=IGNORED)]
    E['playsound'] = [param('sound', 'sound', missing=F(pre + 'syntax error\n\nplaysound <soundname OR scriptname>')),
                      param('looping', 'word', ['looping'], optional=True, unknown=IGNORED)]
    syntax = W(pre + 'syntax error\n\nplayanim <startframe> <endframe> [LOOPING <duration>]')
    E['playanim'] = [param('startframe', 'int', missing=syntax), param('endframe', 'int', missing=syntax),
                     param('looping', 'word', ['looping'], optional=True,
                           note='looping, then how long: milliseconds, untilreachmarker or forever; rate, then the frames a second.'),
                     param('duration', 'duration', ['untilreachmarker', 'forever'], optional=True),
                     param('rate', 'word', ['rate'], optional=True), param('fps', 'int', optional=True)]
    E['wait'] = [param('duration', 'duration', missing=F(pre + 'wait must have a duration'))]
    E['trigger'] = [param('name', 'scripted', missing=F(pre + 'trigger must have a name and an identifier'),
                          unknown=F(pre + 'trigger has unknown name: %s'), note="An AI's ainame, else an entity's scriptname."),
                    param('trigger', 'trigger', missing=F(pre + 'trigger must have a name and an identifier'))]
    E['alertentity'] = [param('targetname', 'marker', rest=True, missing=F(pre + 'alertentity without targetname'),
                              unknown=F(pre + 'alertentity cannot find targetname "%s"'))]
    unknownCommand = 'Scripting: accum: "%s": unknown command' if game == 'sp' else 'Scripting: accum %s: unknown command'
    E['accum'] = [param('buffer', 'accum', missing=F(pre + 'accum without a buffer index'), rng=[None, 7],
                        unknown=F(pre + 'accum buffer is outside range (0 - %i)')),
                  param('command', 'word', ACCUM, missing=F(pre + 'accum without a command'), unknown=F(unknownCommand)),
                  param('value', 'int', missing=F('Scripting: accum %s requires a parameter'))]
    if game == 'sp':
        E['missionfailed'] = keep('sp', 'missionfailed')
        E['missionsuccess'] = [param('mission_level', 'int', missing=F('AI Scripting: missionsuccess requires a mission_level identifier')),
                               param('nodisplay', 'word', ['nodisplay'], optional=True, unknown=F('AI Scripting: missionsuccess with unknown parameter: %s'))]
    else:
        E['missionsuccess'] = [param('mission_level', 'int', rest=True, missing=F(pre + 'missionsuccess requires a mission_level identifier'))]
    E['print'] = [param('text', 'text', rest=True, missing=F(pre + 'print requires some text'))]
    faceSyntax = F(pre + 'syntax: faceangles <pitch> <yaw> <roll> <duration/GOTOTIME>')
    E['faceangles'] = [param('pitch', 'int', missing=faceSyntax), param('yaw', 'int', missing=faceSyntax), param('roll', 'int', missing=faceSyntax),
                       param('duration', 'duration', ['gototime'], missing=F(pre + 'faceangles requires a <pitch> <yaw> <roll> <duration/GOTOTIME>')),
                       param('accel', 'word', ['accel', 'deccel'], optional=True, unknown=IGNORED)]
    tagSyntax = F('G_ScriptAction_TagConnect: syntax: attachtotag <targetname> <tagname>')
    E['attachtotag'] = [param('parent', 'attached', missing=tagSyntax, unknown=F('G_ScriptAction_TagConnect: unable to find entity with targetname "%s"'),
                              note="An entity's targetname, else its scriptname."),
                        param('tag', 'tag', missing=tagSyntax)]
    if game == 'sp':
        E['startcam'] = [param('camera', 'camera', missing=F('G_ScriptAction_Cam: filename parameter required'))]
        E['startcamblack'] = E['startcam']
    E['entityscriptname'] = [param('name', 'scriptfile', rest=True, note='The next load reads maps/<name>.script.')]
    E['aiscriptname'] = [param('name', 'scriptfile', rest=True, note='The next load reads maps/<name>.ai.')]
    E['wm_mapdescription'] = [param('description', 'text')]
    for team, fn in (('axis', 'Axis'), ('allied', 'Allied')):
        E['wm_%s_respawntime' % team] = [param('seconds', 'int', missing=F('G_ScriptAction_%sRespawntime: time parameter required' % fn))]
    E['wm_number_of_objectives'] = [param('count', 'int', missing=F('G_ScriptAction_NumberofObjectives: number parameter required'),
                                          rng=[1, 6], unknown=F('G_ScriptAction_NumberofObjectives: Invalid number of objectives'))]
    descs = [('axis', 'Axis'), ('allied', 'Allied')] + ([('short_axis', 'ShortAxis'), ('short_allied', 'ShortAllied')] if game == 'mp' else [])
    for key, fn in descs:
        E['wm_objective_%s_desc' % key] = [
            param('objective', 'int', missing=F('G_ScriptAction_Objective%sDesc: number parameter required' % fn), rng=[1, 6],
                  unknown=F('G_ScriptAction_Objective%sDesc: Invalid objective number' % fn)),
            param('description', 'text', missing=F('G_ScriptAction_Objective%sDesc: description parameter required' % fn))]
    if game == 'mp':
        E['wm_objective_image'] = [param('objective', 'int', missing=F('G_ScriptAction_ObjectiveImage: number parameter required'), rng=[1, 6],
                                         unknown=F('G_ScriptAction_ObjectiveImage: Invalid objective number')),
                                   param('shader', 'shader', missing=F('G_ScriptAction_ObjectiveImage: shadername parameter required'))]
    E['wm_setwinner'] = [param('team', 'int', missing=F('G_ScriptAction_SetWinner: number parameter required'), rng=[-1, 1],
                               unknown=F('G_ScriptAction_SetWinner: Invalid team number'), note='0 the Axis, 1 the Allies, -1 neither.')]
    E['wm_set_objective_status'] = [
        param('objective', 'int', missing=F('G_ScriptAction_SetObjectiveStatus: number parameter required'), rng=[1, 6],
              unknown=F('G_ScriptAction_SetObjectiveStatus: Invalid objective number')),
        param('status', 'int', missing=F('G_ScriptAction_SetObjectiveStatus: status parameter required'), rng=[-1, 1],
              unknown=F('G_ScriptAction_SetObjectiveStatus: Invalid status number'), note='-1 neutral, 0 held by the Axis, 1 by the Allies.')]
    if game == 'mp':
        E['wm_set_defending_team'] = [param('team', 'int', missing=F('G_ScriptAction_SetDefendingTeam: number parameter required'), rng=[0, 1],
                                            unknown=F('G_ScriptAction_SetDefendingTeam: Invalid team number'), note='0 the Axis, 1 the Allies.')]
        E['wm_overview_image'] = [param('shader', 'shader', missing=F('G_ScriptAction_OverviewImage: shader name required'))]
    E['wm_announce'] = [param('text', 'text', missing=F('G_ScriptAction_Announce: statement parameter required'))]
    E['wm_set_round_timelimit'] = [param('minutes', 'float', missing=F('G_ScriptAction_SetRoundTimelimit: number parameter required'))]
    E['sethealth'] = [param('health', 'int', rest=True, missing=F('G_ScriptAction_SetHealth: sethealth requires a health value'))]
    if game == 'sp':
        for a in ('mu_start', 'mu_play', 'mu_stop', 'mu_fade', 'mu_queue'): E[a] = keep('sp', a)
    return E

SPEC = {'ai': AI, 'sp': entity('sp'), 'mp': entity('mp')}
# summaries in a mod author's words, where the reading put the engine's
SUMMARY = {
 'ai': {
  'gotomarker': 'Run to an ai_marker, aiming and firing at a target on the way if one is given.',
  'walktomarker': 'Walk to an ai_marker; without nostop, it also waits until it has stopped.',
  'crouchtomarker': 'Crouch-walk to an ai_marker.',
  'selectweapon': 'Switch to the weapon and keep it until told otherwise.',
  'suggestweapon': 'Suggest to the player that they switch to the weapon.',
  'godmode': 'Turn invulnerability on or off.',
  'endgame': 'End the game.',
  'foundsecret': 'Count a secret as found, and tell the player.',
  'noavoid': 'Stop avoiding danger.',
  'avoid': 'Avoid danger again (after noavoid).',
  'denyactivate': 'Refuse what raised this event (the player activating it, say).',
  'lightningdamage': 'Turn on damage from lightning; anything but on turns it off.',
  'deny': 'Refuse what raised this event, as denyactivate does.',
  'headlook': 'Turn head-looking on or off.',
  'knockback': 'Turn knockback from damage on or off.',
  'parachute': 'Turn the parachute on or off.',
  'cigarette': 'Light the cigarette, or put it out.',
  'startcam': 'Play the camera path cameras/<name>.camera.',
  'startcamblack': 'Play the camera path cameras/<name>.camera, starting from black.',
  'entityscriptname': 'Make the next load read maps/<name>.script for the entities.',
  'aiscriptname': 'Make the next load read maps/<name>.ai for the AI characters.',
  'notarget': 'Make the character ignored by enemies, or not.',
  'cvar': 'Set a cvar.',
  'explicit_routing': 'Turn explicit routing on or off.',
  'lockplayer': 'Lock the character\'s controls, or free them.',
  'anim_condition': 'Set one of the character\'s animation-script conditions to a value.',
  'spawncast': 'No longer works: the game stops at it. Use trigger_spawn.',
 },
 'sp': {
  'startcam': 'Play the camera path cameras/<name>.camera on the player\'s view.',
  'wm_endround': 'End the round (multiplayer).',
 },
 'mp': {
  'missionfailed': 'Left from single player: kills the player character if there is one, and prints Mission Failed. Takes nothing.',
  'missionsuccess': 'Left from single player: sets the player\'s mission level. Crashes the game where there is no player character.',
  'wm_endround': 'End the round, unless it is over already.',
  'remove': 'Remove this entity.',
 },
}
KINDS = {'word', 'int', 'float', 'duration', 'text', 'tag', 'accum', 'cvar', 'any', 'marker', 'cast', 'target', 'scripted', 'attached',
         'trigger', 'item', 'sound', 'music', 'camera', 'animation', 'animvalue', 'map', 'scriptfile', 'shader', 'attribute'}
out = {'about': 'Return to Castle Wolfenstein\'s script actions\' params, read from iortcw\'s action functions '
                '(ai_cast_script_actions.c, SP and MP g_script_actions.c): each param\'s kind, its words, and what the game says '
                '(G_Error: fatal) when it is missing or names nothing. Written by Scripts/wolf-script-actions/curate.py, read by Scripts/gen-wolf-script-tables.py.'}
for game in ('ai', 'sp', 'mp'):
    rows = []
    for r in d[game]:
        a = r['action']
        if a in SPEC[game]:
            params = copy.deepcopy(SPEC[game][a])
        else:
            params = keep(game, a)
            if params: print('kept from the draft:', game, a, [p['name'] + ':' + p['kind'] for p in params])
        for p in params:
            assert p['kind'] in KINDS, (game, a, p)
            # a word param that is the rest of the line is a list of its words (gotomarker's flags), never one word
            assert not (p['kind'] == 'word' and p.get('rest') and not p['optional']), (game, a, p)
        row = {'action': a, 'function': r['function'], 'summary': SUMMARY[game].get(a, r['summary']), 'params': params}
        if game == 'ai' and a in FAILS: row['fails'] = FAILS[a]
        rows.append(row)
    out[game] = rows
json.dump(out, open(OUT, 'w'), indent=1, ensure_ascii=False)
print('written', OUT, {g: len(out[g]) for g in ('ai', 'sp', 'mp')})
