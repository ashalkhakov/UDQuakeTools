// Generated from Sources/Libraries/UDEffects/Data/effects.json by
// Scripts/gen-effects-tables.py: the words of each list, in the data's order.
// Do not edit; regenerate.

static const UDEffectRow UDEffectTopLevelRows[] = {
    { "repeatDelay", NULL, "<milliseconds>", "Milliseconds a looping effect waits before playing again; the game takes it only as the file's first pair.", 0u, 3, UDEffectReadRepeatDelay, UDEffectFieldNone },
};

static const UDEffectRow UDEffectTypeRows[] = {
    { "particle", NULL, "", "A sprite that always faces the viewer.", 1u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "line", NULL, "", "A flat strip from origin to origin2, as wide as its size.", 2u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "tail", NULL, "", "A streak behind a moving point: a line from where it is back along where it came from, as long as its length.", 3u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "sound", NULL, "", "Plays one of its sounds where it is made, once.", 6u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "cylinder", NULL, "", "A tube or cone along the effect's direction: size is one end's radius, size2 the other's, length how long it is.", 4u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "electricity", NULL, "", "A jagged bolt from origin to origin2; the flags useModel, usePhysics and useBBox make it taper, fork and grow.", 9u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "emitter", NULL, "", "Moves like a particle, may carry a model, and leaves its emitfx behind at intervals as it goes.", 5u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "decal", NULL, "", "A mark projected onto the surface where it is made.", 7u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "orientedparticle", NULL, "", "A flat sprite lying across the effect's direction instead of facing the viewer.", 8u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "fxrunner", NULL, "", "Starts one of its playfx effects where it is made.", 10u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "light", NULL, "", "A dynamic light: its size is the radius, its rgb the colour.", 11u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "cameraShake", NULL, "", "Shakes the view of players near it: intensity is how hard, radius how far, life how long.", 12u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "flash", NULL, "", "Fills the view with its shader and colour when the viewer faces it closely enough.", 13u, 3, UDEffectReadNone, UDEffectFieldNone },
};

static const UDEffectRow UDEffectKeyRows[] = {
    { "count", NULL, "<min> [max]", "How many copies are made each time the effect plays.", 0u, 3, UDEffectReadRange, UDEffectFieldSpawnCount },
    { "shaders", NULL, "<shader> or [ <shader> \342\200\246 ]", "Shaders to draw it with; each copy takes one at random.", 0u, 3, UDEffectReadMedia, UDEffectFieldShaders },
    { "shader", "shaders", "<shader> or [ <shader> \342\200\246 ]", "Shaders to draw it with; each copy takes one at random.", 0u, 3, UDEffectReadMedia, UDEffectFieldShaders },
    { "models", NULL, "<model> or [ <model> \342\200\246 ]", "Models an emitter carries, one at random per copy. Also turns on useModel.", 0u, 3, UDEffectReadMedia, UDEffectFieldModels },
    { "model", "models", "<model> or [ <model> \342\200\246 ]", "Models an emitter carries, one at random per copy. Also turns on useModel.", 0u, 3, UDEffectReadMedia, UDEffectFieldModels },
    { "sounds", NULL, "<sound> or [ <sound> \342\200\246 ]", "Sound files to play; each copy plays one at random.", 0u, 3, UDEffectReadMedia, UDEffectFieldSounds },
    { "sound", "sounds", "<sound> or [ <sound> \342\200\246 ]", "Sound files to play; each copy plays one at random.", 0u, 3, UDEffectReadMedia, UDEffectFieldSounds },
    { "impactfx", NULL, "<effect> or [ <effect> \342\200\246 ]", "Effects started where it hits something. Also turns on impactFx and usePhysics.", 0u, 3, UDEffectReadEffects, UDEffectFieldImpactFx },
    { "deathfx", NULL, "<effect> or [ <effect> \342\200\246 ]", "Effects started where it ends. Also turns on deathFx.", 0u, 3, UDEffectReadEffects, UDEffectFieldDeathFx },
    { "emitfx", NULL, "<effect> or [ <effect> \342\200\246 ]", "Effects an emitter drops along its path (spaced by density and variance). Also turns on emitFx.", 0u, 3, UDEffectReadEffects, UDEffectFieldEmitterFx },
    { "playfx", NULL, "<effect> or [ <effect> \342\200\246 ]", "Effects an fxrunner starts.", 0u, 3, UDEffectReadEffects, UDEffectFieldPlayFx },
    { "life", NULL, "<min> [max]", "How many milliseconds it lasts.", 0u, 3, UDEffectReadRange, UDEffectFieldLife },
    { "cullrange", NULL, "<distance>", "Single player: it is not made when the effect plays farther than this from the viewer. Multiplayer accepts the key and ignores it.", 0u, 3, UDEffectReadCullRange, UDEffectFieldCullRange },
    { "delay", NULL, "<min> [max]", "Milliseconds after the effect starts before it is made.", 0u, 3, UDEffectReadRange, UDEffectFieldSpawnDelay },
    { "bounce", NULL, "<min> [max]", "The share of its speed it keeps after a bounce; a camera shake's strength; a bolt's jaggedness. Multiplayer also turns on usePhysics.", 0u, 3, UDEffectReadElasticity, UDEffectFieldElasticity },
    { "intensity", "bounce", "<min> [max]", "Another name for bounce, used for a camera shake's strength.", 0u, 3, UDEffectReadElasticity, UDEffectFieldElasticity },
    { "min", NULL, "<x> <y> <z>", "The low corner of the box it collides with. Also turns on useBBox and usePhysics.", 0u, 3, UDEffectReadBox, UDEffectFieldMin },
    { "max", NULL, "<x> <y> <z>", "The high corner of the box it collides with. Also turns on useBBox and usePhysics.", 0u, 3, UDEffectReadBox, UDEffectFieldMax },
    { "angle", NULL, "<pitch> <yaw> <roll> [<pitch> <yaw> <roll>]", "An emitter's starting angles, added to the effect's direction.", 0u, 3, UDEffectReadVector, UDEffectFieldAngle },
    { "angles", "angle", "<pitch> <yaw> <roll> [<pitch> <yaw> <roll>]", "An emitter's starting angles, added to the effect's direction.", 0u, 3, UDEffectReadVector, UDEffectFieldAngle },
    { "angleDelta", NULL, "<pitch> <yaw> <roll> [<pitch> <yaw> <roll>]", "How fast an emitter's angles change (a hundredth of this per millisecond).", 0u, 3, UDEffectReadVector, UDEffectFieldAngleDelta },
    { "velocity", NULL, "<x> <y> <z> [<x> <y> <z>]", "Starting speed along the effect's forward, right and up (the world's axes with absoluteVel).", 0u, 3, UDEffectReadVector, UDEffectFieldVel },
    { "vel", "velocity", "<x> <y> <z> [<x> <y> <z>]", "Starting speed along the effect's forward, right and up (the world's axes with absoluteVel).", 0u, 3, UDEffectReadVector, UDEffectFieldVel },
    { "acceleration", NULL, "<x> <y> <z> [<x> <y> <z>]", "Change of speed per second along forward, right and up (the world's axes with absoluteAccel).", 0u, 3, UDEffectReadVector, UDEffectFieldAccel },
    { "accel", "acceleration", "<x> <y> <z> [<x> <y> <z>]", "Change of speed per second along forward, right and up (the world's axes with absoluteAccel).", 0u, 3, UDEffectReadVector, UDEffectFieldAccel },
    { "gravity", NULL, "<min> [max]", "Added to the vertical acceleration: negative pulls it down.", 0u, 3, UDEffectReadRange, UDEffectFieldGravity },
    { "density", NULL, "<min> [max]", "An emitter's distance between the effects it drops.", 0u, 3, UDEffectReadRange, UDEffectFieldDensity },
    { "variance", NULL, "<min> [max]", "How much an emitter's drop distance varies either way.", 0u, 3, UDEffectReadRange, UDEffectFieldVariance },
    { "origin", NULL, "<x> <y> <z> [<x> <y> <z>]", "Offset from where the effect plays, along forward, right and up (the world's axes with cheapOrgCalc).", 0u, 3, UDEffectReadVector, UDEffectFieldOrigin1 },
    { "origin2", NULL, "<x> <y> <z> [<x> <y> <z>]", "The far end of a line or bolt, from where the effect plays (from origin with org2isOffset).", 0u, 3, UDEffectReadVector, UDEffectFieldOrigin2 },
    { "radius", NULL, "<min> [max]", "The sphere's or cylinder's radius for orgOnSphere and orgOnCylinder; a camera shake's reach.", 0u, 3, UDEffectReadRange, UDEffectFieldRadius },
    { "height", NULL, "<min> [max]", "The cylinder's height for orgOnCylinder; the sphere's vertical radius for orgOnSphere.", 0u, 3, UDEffectReadRange, UDEffectFieldHeight },
    { "wind", NULL, "<min> [max]", "Multiplayer: how strongly wind pushes it (with affectedByWind).", 0u, 2, UDEffectReadWind, UDEffectFieldWindModifier },
    { "rotation", NULL, "<min> [max]", "A sprite's or decal's turn, in degrees.", 0u, 3, UDEffectReadRange, UDEffectFieldRotation },
    { "rotationDelta", NULL, "<min> [max]", "How fast a sprite turns (a hundredth of this, in degrees, per millisecond, slowing over time).", 0u, 3, UDEffectReadRange, UDEffectFieldRotationDelta },
    { "flags", NULL, "<flag> \342\200\246", "Primitive flags; the game reads up to seven words.", 0u, 3, UDEffectReadFlags, UDEffectFieldFlags },
    { "flag", "flags", "<flag> \342\200\246", "Primitive flags; the game reads up to seven words.", 0u, 3, UDEffectReadFlags, UDEffectFieldFlags },
    { "spawnFlags", NULL, "<flag> \342\200\246", "Flags for how and where it is made; the game reads up to seven words.", 0u, 3, UDEffectReadFlags, UDEffectFieldSpawnFlags },
    { "spawnFlag", "spawnFlags", "<flag> \342\200\246", "Flags for how and where it is made; the game reads up to seven words.", 0u, 3, UDEffectReadFlags, UDEffectFieldSpawnFlags },
    { "name", NULL, "<name>", "A label for people reading the file; the game keeps it and does nothing with it.", 0u, 3, UDEffectReadName, UDEffectFieldName },
    { "materialImpact", NULL, "shellsound", "Multiplayer: what it does to the surface it hits (shellsound: a shell's clatter).", 0u, 2, UDEffectReadMaterialImpact, UDEffectFieldMaterialImpact },
};

static const UDEffectRow UDEffectGroupRows[] = {
    { "rgb", NULL, "", "Its colour from start to end of its life: start, end, parm, flags.", 4u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "alpha", NULL, "", "Its opacity from start to end of its life: start, end, parm, flags.", 0u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "size", NULL, "", "Its size over its life: a sprite's radius, a line's width, a cylinder's first radius, a light's reach.", 8u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "width", "size", "", "Its size over its life: a sprite's radius, a line's width, a cylinder's first radius, a light's reach.", 8u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "size2", NULL, "", "Its second size over its life: a cylinder's other radius.", 16u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "width2", "size2", "", "Its second size over its life: a cylinder's other radius.", 16u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "length", NULL, "", "Its length over its life: a tail's or a cylinder's.", 12u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "height", "length", "", "Its length over its life: a tail's or a cylinder's.", 12u, 3, UDEffectReadNone, UDEffectFieldNone },
};

static const UDEffectRow UDEffectGroupKeyRows[] = {
    { "start", NULL, "<min> [max] (rgb: <r> <g> <b> [<r> <g> <b>])", "The value at the start, chosen between min and max for each copy.", 0u, 3, UDEffectReadRgbOrRange, UDEffectFieldNone },
    { "end", NULL, "<min> [max] (rgb: <r> <g> <b> [<r> <g> <b>])", "The value at the end, chosen between min and max for each copy.", 0u, 3, UDEffectReadRgbOrRange, UDEffectFieldNone },
    { "parm", NULL, "<min> [max]", "The flags' parameter: for nonlinear and clamp the turning point as a percentage of its life, for wave the frequency.", 0u, 3, UDEffectReadRange, UDEffectFieldNone },
    { "parms", "parm", "<min> [max]", "The flags' parameter: for nonlinear and clamp the turning point as a percentage of its life, for wave the frequency.", 0u, 3, UDEffectReadRange, UDEffectFieldNone },
    { "flags", NULL, "<flag> \342\200\246", "How it goes from start to end; the game reads up to four words.", 0u, 3, UDEffectReadGroupFlags, UDEffectFieldNone },
    { "flag", "flags", "<flag> \342\200\246", "How it goes from start to end; the game reads up to four words.", 0u, 3, UDEffectReadGroupFlags, UDEffectFieldNone },
};

static const UDEffectRow UDEffectFlagRows[] = {
    { "useModel", NULL, "", "Draws an emitter's model. On a bolt: tapers it.", 16777216u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "useBBox", NULL, "", "Collides as a box (min, max) instead of a point. On a bolt: grows it along its life.", 67108864u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "usePhysics", NULL, "", "Moves and collides with the world. On a bolt: forks it.", 33554432u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "expensivePhysics", NULL, "", "Traces against the world every frame; multiplayer collides only with this set.", 8388608u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "ghoul2Collision", NULL, "", "Collides with animated models too (turns on usePhysics and expensivePhysics as well).", 42074112u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "ghoul2Decals", NULL, "", "Its decal may also land on animated models.", 262144u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "impactKills", NULL, "", "Ends when it hits something.", 1073741824u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "impactFx", NULL, "", "Starts its impactfx where it hits something.", 2147483648u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "deathFx", NULL, "", "Starts its deathfx where it ends.", 536870912u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "useAlpha", NULL, "", "Fades by its alpha; without it the alpha darkens its colour.", 134217728u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "emitFx", NULL, "", "An emitter drops its emitfx as it moves.", 268435456u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "depthHack", NULL, "", "Drawn over nearby geometry and not culled up close.", 1048576u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "relative", NULL, "", "Multiplayer: follows what played it; with nothing to follow it ends.", 2097152u, 2, UDEffectReadNone, UDEffectFieldNone },
    { "setShaderTime", NULL, "", "Its shader's animation starts when it is made.", 4194304u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "paperPhysics", NULL, "", "Multiplayer, emitters: drifts and tumbles like falling paper.", 65536u, 2, UDEffectReadNone, UDEffectFieldNone },
    { "localizedFlash", NULL, "", "Multiplayer, flashes: drawn at its own place on the screen, not over all of it.", 65536u, 2, UDEffectReadNone, UDEffectFieldNone },
    { "playerView", NULL, "", "Multiplayer, particles: drawn flat on the screen at a random place.", 65536u, 2, UDEffectReadNone, UDEffectFieldNone },
};

static const UDEffectRow UDEffectSpawnFlagRows[] = {
    { "org2fromTrace", NULL, "", "origin2 is where a line along the effect's direction first hits the world.", 16u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "traceImpactFx", NULL, "", "Starts an impactfx where that line hits.", 32u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "org2isOffset", NULL, "", "origin2 offsets the end of that line before it is traced.", 64u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "cheapOrgCalc", NULL, "", "origin is in the world's axes, not the effect's.", 256u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "cheapOrg2Calc", NULL, "", "origin2 is in the world's axes, not the effect's.", 512u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "absoluteVel", NULL, "", "velocity is in the world's axes.", 1024u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "absoluteAccel", NULL, "", "acceleration is in the world's axes.", 2048u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "orgOnSphere", NULL, "", "Made at a random point on a sphere (radius, height) around origin.", 1u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "orgOnCylinder", NULL, "", "Made at a random point on a cylinder (radius, height) around the effect's direction.", 4u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "axisFromSphere", NULL, "", "Points outward from the sphere's or cylinder's centre.", 2u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "randrotaroundfwd", NULL, "", "Turned by a random angle about the effect's direction.", 4096u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "evenDistribution", NULL, "", "The copies' delays are spread evenly over the delay's range instead of chosen at random.", 8192u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "rgbComponentInterpolation", NULL, "", "Colours are chosen on the straight line from min to max, not anywhere in the box between them.", 16384u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "lessAttenuation", NULL, "", "Single player: its sound is heard from farther away.", 131072u, 1, UDEffectReadNone, UDEffectFieldNone },
    { "affectedByWind", NULL, "", "Multiplayer: wind pushes it (wind).", 65536u, 2, UDEffectReadNone, UDEffectFieldNone },
};

static const UDEffectRow UDEffectGroupFlagRows[] = {
    { "linear", NULL, "", "Goes evenly from start to end over its life.", 1u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "nonlinear", NULL, "", "Holds the start until parm percent of its life, then goes evenly to the end.", 4u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "wave", NULL, "", "Swings between start and end; parm is how fast.", 8u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "random", NULL, "", "Takes a random value between the end and its current value every frame.", 2u, 3, UDEffectReadNone, UDEffectFieldNone },
    { "clamp", NULL, "", "Goes from start to end until parm percent of its life, then holds the end.", 12u, 3, UDEffectReadNone, UDEffectFieldNone },
};

static const UDEffectRow UDEffectMaterialImpactRows[] = {
    { "shellsound", NULL, "", "Plays the sound of a spent shell landing on the surface hit.", 1u, 2, UDEffectReadNone, UDEffectFieldNone },
};

// UDEffectDialect.h's constants are the data's.
_Static_assert(UDFxLinear == 1u, "bits.linear");
_Static_assert(UDFxRand == 2u, "bits.random");
_Static_assert(UDFxNonLinear == 4u, "bits.nonlinear");
_Static_assert(UDFxWave == 8u, "bits.wave");
_Static_assert(UDFxClamp == 12u, "bits.clamp");
_Static_assert(UDFxGenericMask == 15u, "bits.genericMask");
_Static_assert(UDFxParmMask == 12u, "bits.parmMask");
_Static_assert(UDFxAlphaShift == 0u, "bits.alphaShift");
_Static_assert(UDFxRGBShift == 4u, "bits.rgbShift");
_Static_assert(UDFxSizeShift == 8u, "bits.sizeShift");
_Static_assert(UDFxLengthShift == 12u, "bits.lengthShift");
_Static_assert(UDFxSize2Shift == 16u, "bits.size2Shift");
_Static_assert(UDFxPaperPhysics == 65536u, "bits.paperPhysics");
_Static_assert(UDFxLocalizedFlash == 65536u, "bits.localizedFlash");
_Static_assert(UDFxPlayerView == 65536u, "bits.playerView");
_Static_assert(UDFxGhoul2Trace == 131072u, "bits.ghoul2Trace");
_Static_assert(UDFxGhoul2Decals == 262144u, "bits.ghoul2Decals");
_Static_assert(UDFxDepthHack == 1048576u, "bits.depthHack");
_Static_assert(UDFxRelative == 2097152u, "bits.relative");
_Static_assert(UDFxSetShaderTime == 4194304u, "bits.setShaderTime");
_Static_assert(UDFxExpensivePhysics == 8388608u, "bits.expensivePhysics");
_Static_assert(UDFxAttachedModel == 16777216u, "bits.attachedModel");
_Static_assert(UDFxApplyPhysics == 33554432u, "bits.applyPhysics");
_Static_assert(UDFxUseBBox == 67108864u, "bits.useBBox");
_Static_assert(UDFxUseAlpha == 134217728u, "bits.useAlpha");
_Static_assert(UDFxEmitFx == 268435456u, "bits.emitFx");
_Static_assert(UDFxDeathRunsFx == 536870912u, "bits.deathRunsFx");
_Static_assert(UDFxKillOnImpact == 1073741824u, "bits.killOnImpact");
_Static_assert(UDFxImpactRunsFx == 2147483648u, "bits.impactRunsFx");
_Static_assert(UDFxTaper == 16777216u, "bits.taper");
_Static_assert(UDFxBranch == 33554432u, "bits.branch");
_Static_assert(UDFxGrow == 67108864u, "bits.grow");
_Static_assert(UDFxOrg2FromTrace == 16u, "spawnFlags.org2fromTrace");
_Static_assert(UDFxTraceImpactFx == 32u, "spawnFlags.traceImpactFx");
_Static_assert(UDFxOrg2IsOffset == 64u, "spawnFlags.org2isOffset");
_Static_assert(UDFxCheapOrgCalc == 256u, "spawnFlags.cheapOrgCalc");
_Static_assert(UDFxCheapOrg2Calc == 512u, "spawnFlags.cheapOrg2Calc");
_Static_assert(UDFxVelIsAbsolute == 1024u, "spawnFlags.absoluteVel");
_Static_assert(UDFxAccelIsAbsolute == 2048u, "spawnFlags.absoluteAccel");
_Static_assert(UDFxOrgOnSphere == 1u, "spawnFlags.orgOnSphere");
_Static_assert(UDFxOrgOnCylinder == 4u, "spawnFlags.orgOnCylinder");
_Static_assert(UDFxAxisFromSphere == 2u, "spawnFlags.axisFromSphere");
_Static_assert(UDFxRandRotAroundFwd == 4096u, "spawnFlags.randrotaroundfwd");
_Static_assert(UDFxEvenDistribution == 8192u, "spawnFlags.evenDistribution");
_Static_assert(UDFxRGBComponentInterp == 16384u, "spawnFlags.rgbComponentInterpolation");
_Static_assert(UDFxSndLessAttenuation == 131072u, "spawnFlags.lessAttenuation");
_Static_assert(UDFxAffectedByWind == 65536u, "spawnFlags.affectedByWind");
_Static_assert(UDEffectPrimitiveParticle == 1, "primitiveTypes.particle");
_Static_assert(UDEffectPrimitiveLine == 2, "primitiveTypes.line");
_Static_assert(UDEffectPrimitiveTail == 3, "primitiveTypes.tail");
_Static_assert(UDEffectPrimitiveSound == 6, "primitiveTypes.sound");
_Static_assert(UDEffectPrimitiveCylinder == 4, "primitiveTypes.cylinder");
_Static_assert(UDEffectPrimitiveElectricity == 9, "primitiveTypes.electricity");
_Static_assert(UDEffectPrimitiveEmitter == 5, "primitiveTypes.emitter");
_Static_assert(UDEffectPrimitiveDecal == 7, "primitiveTypes.decal");
_Static_assert(UDEffectPrimitiveOrientedParticle == 8, "primitiveTypes.orientedparticle");
_Static_assert(UDEffectPrimitiveFxRunner == 10, "primitiveTypes.fxrunner");
_Static_assert(UDEffectPrimitiveLight == 11, "primitiveTypes.light");
_Static_assert(UDEffectPrimitiveCameraShake == 12, "primitiveTypes.cameraShake");
_Static_assert(UDEffectPrimitiveScreenFlash == 13, "primitiveTypes.flash");
