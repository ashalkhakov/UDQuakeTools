// Generated from Sources/Libraries/UDEffects/Data/effects.json by
// Scripts/gen-effects-tables.py: read modes, fields, limits, defaults, the
// numbers of play and of the floor. Do not edit; regenerate.

/// How a key's value is read (the data's readModes).
typedef NS_ENUM(uint8_t, UDEffectRead) {
    UDEffectReadNone = 0,
    UDEffectReadInt,  ///< a whole number
    UDEffectReadRange,  ///< one number (min = max) or two (min, max)
    UDEffectReadVector,  ///< three numbers (each axis min = max) or six (the mins, then the maxes)
    UDEffectReadBox,  ///< three numbers, or six of which the last three count; turns on useBBox and usePhysics
    UDEffectReadFlags,  ///< blank-separated flag names, at most seven read
    UDEffectReadGroupFlags,  ///< blank-separated group flag names, at most four read
    UDEffectReadMedia,  ///< one name, or a [ ] list of names
    UDEffectReadEffects,  ///< one effect name, or a [ ] list, each looked up as a file
    UDEffectReadElasticity,  ///< a range; multiplayer also turns on usePhysics
    UDEffectReadWind,  ///< a range (multiplayer only)
    UDEffectReadMaterialImpact,  ///< a material impact name (multiplayer only)
    UDEffectReadName,  ///< any text
    UDEffectReadCullRange,  ///< single player: a whole number, kept squared; multiplayer: ignored
    UDEffectReadRepeatDelay,  ///< a whole number, read only as the file's first pair
    UDEffectReadRgbOrRange,  ///< in rgb: a vector of colours; elsewhere a range
};

/// What a primitive's key is read into (the data's primitiveKeys[].field).
typedef NS_ENUM(uint8_t, UDEffectField) {
    UDEffectFieldNone = 0,
    UDEffectFieldSpawnCount,
    UDEffectFieldShaders,
    UDEffectFieldModels,
    UDEffectFieldSounds,
    UDEffectFieldImpactFx,
    UDEffectFieldDeathFx,
    UDEffectFieldEmitterFx,
    UDEffectFieldPlayFx,
    UDEffectFieldLife,
    UDEffectFieldCullRange,
    UDEffectFieldSpawnDelay,
    UDEffectFieldElasticity,
    UDEffectFieldMin,
    UDEffectFieldMax,
    UDEffectFieldAngle,
    UDEffectFieldAngleDelta,
    UDEffectFieldVel,
    UDEffectFieldAccel,
    UDEffectFieldGravity,
    UDEffectFieldDensity,
    UDEffectFieldVariance,
    UDEffectFieldOrigin1,
    UDEffectFieldOrigin2,
    UDEffectFieldRadius,
    UDEffectFieldHeight,
    UDEffectFieldWindModifier,
    UDEffectFieldRotation,
    UDEffectFieldRotationDelta,
    UDEffectFieldFlags,
    UDEffectFieldSpawnFlags,
    UDEffectFieldName,
    UDEffectFieldMaterialImpact,
};

static NSString *const UDFxEffectsFolder = @"effects/";
static NSString *const UDFxEffectsExtension = @".efx";
static NSString *const UDFxEffectsMPPrefix = @"effects";

enum { UDFxLimitMaxPrimitives = 24 };
enum { UDFxLimitTokenBytes = 1024 };
enum { UDFxLimitMaxFlags = 7 };
enum { UDFxLimitMaxGroupFlags = 4 };
enum { UDFxLimitMpMaxFileBytes = 65535 };
enum { UDFxLimitMaxEffects = 1800 };
enum { UDFxLimitMax2DPictures = 64 };
enum { UDFxLimitPicture2DScale = 10 };
enum { UDFxLimitMaxMessages = 200 };
enum { UDFxLimitTraceDistance = 16384 };
enum { UDFxLimitEmitterStepMs = 12 };

static const float UDFxDefaultLife = 50.0f;
static const float UDFxDefaultSpawnCount = 1.0f;
static const float UDFxDefaultSpawnDelay = 0.0f;
static const float UDFxDefaultRadius = 10.0f;
static const float UDFxDefaultHeight = 10.0f;
static const float UDFxDefaultWindModifierSP = 0.0f;
static const float UDFxDefaultWindModifierMP = 1.0f;
static const float UDFxDefaultRgbStart = 1.0f;
static const float UDFxDefaultRgbEnd = 1.0f;
static const float UDFxDefaultAlphaStart = 1.0f;
static const float UDFxDefaultAlphaEnd = 1.0f;
static const float UDFxDefaultSizeStart = 1.0f;
static const float UDFxDefaultSizeEnd = 1.0f;
static const float UDFxDefaultSize2Start = 1.0f;
static const float UDFxDefaultSize2End = 1.0f;
static const float UDFxDefaultLengthStart = 1.0f;
static const float UDFxDefaultLengthEnd = 1.0f;
static const float UDFxDefaultParms = 0.0f;
static const float UDFxDefaultVariance = 1.0f;
static const float UDFxDefaultDensity = 10.0f;
static const float UDFxDefaultElasticitySP = 0.0f;
static const float UDFxDefaultElasticityMP = 0.1f;
static const float UDFxDefaultCullRange = 0.0f;
static const float UDFxDefaultFlags = 0.0f;
static const float UDFxDefaultSpawnFlags = 0.0f;
static const float UDFxDefaultMaterialImpact = 0.0f;
static const float UDFxDefaultOther = 0.0f;

static const unsigned int UDFxPlaySeed = 2309737967u;
enum { UDFxPlayRandomMultiplier = 214013 };
enum { UDFxPlayRandomIncrement = 2531011 };
enum { UDFxPlayRandomShift = 17 };
enum { UDFxPlayRandomRange = 32768 };
enum { UDFxPlayViewWidth = 640 };
enum { UDFxPlayViewHeight = 480 };
enum { UDFxPlayViewFovX = 90 };
static const float UDFxPlayViewFovY = 73.74f;
static const float UDFxPlayViewVieworg[3] = { 128.0f, 0.0f, 0.0f };
static const float UDFxPlayViewForward[3] = { -1.0f, 0.0f, 0.0f };
static const float UDFxPlayViewLeft[3] = { 0.0f, -1.0f, 0.0f };
static const float UDFxPlayViewUp[3] = { 0.0f, 0.0f, 1.0f };
enum { UDFxPlayNearCull = 16 };
enum { UDFxPlayCountScale = 1 };
static const float UDFxPlayPi = 3.14159f;
static const float UDFxPlayWaveScale = 0.001f;
static const float UDFxPlayPercent = 0.01f;
static const float UDFxPlayRotationPerMs = 0.01f;
static const float UDFxPlayRotationDeltaDecayPerMs = 0.0007f;
static const float UDFxPlayAngleDeltaPerMs = 0.01f;
enum { UDFxPlayMpBounceStopSpeedSquared = 100 };
enum { UDFxPlaySpBounceStopUpSpeed = 4 };
enum { UDFxPlayElectricitySeedScale = 1265536 };
static const float UDFxPlayEmitterStillAngleDeltaScale = 0.7f;
enum { UDFxPlayPaperFrameMs = 20 };
static const float UDFxPlayPaperVelocityKeep = 0.8f;
static const float UDFxPlayPaperVelocityBase = 0.2f;
static const float UDFxPlayPaperVelocityDrag = 0.92f;
static const float UDFxPlayPaperPush = 1.5f;
enum { UDFxPlayPaperPushScale = 4 };
static const float UDFxPlayPaperTilt = 0.97f;
static const float UDFxPlayPaperTiltKeep = 0.4f;
static const float UDFxPlayPaperTiltBase = 0.6f;
static const float UDFxPlayPaperSpin = 0.96f;
static const float UDFxPlayPaperSpinKeep = 0.1f;
static const float UDFxPlayPaperSpinBase = 0.9f;
enum { UDFxPlayFlashFarDistance = 900 };
enum { UDFxPlayFlashNearDistance = 100 };
static const float UDFxPlayFlashFacing = 0.5f;
static const float UDFxPlayFlashFacingBoost = 1.1f;
enum { UDFxPlayFlashSpriteDistance = 12 };
enum { UDFxPlayFlashScreenWidth = 640 };
enum { UDFxPlayFlashScreenHeight = 480 };
static const float UDFxPlayFlashMinDepth = 0.01f;
static const float UDFxPlayPlayerViewScreen[2] = { 639.0f, 479.0f };
static const float UDFxPlayImpactFacing[3] = { 0.0f, 1.0f, 0.0f };
enum { UDFxPlaySoundVolume = -1 };
enum { UDFxPlaySoundRadius = -1 };

enum { UDFxFloorDefaultMarkCount = 100 };
enum { UDFxFloorMaxMarks = 500 };
static const float UDFxFloorTraceStopShort = 0.125f;
enum { UDFxFloorProjectionDepth = 20 };
enum { UDFxFloorFrontDepth = 32 };
static const float UDFxFloorClipEpsilon = 0.5f;
static const float UDFxFloorMinUpFacing = 0.5f;
enum { UDFxFloorMaxFragments = 128 };
enum { UDFxFloorMaxPoints = 384 };
enum { UDFxFloorMaxPointsPerFragment = 10 };
enum { UDFxFloorFadeMs = 1000 };
