// v266.220: Definición de Mecánicas de Ataque
// v266.220: Definición de Mecánicas de Ataque
// v900.0: Cada mecánica soporta sound configurables (assets/Sonidos/Mecanicas/)
const MECHANIC_SOUND_FIELDS = ["sound", "soundVolumePercent", "soundMaxDist"];
const DEFAULT_MECHANICS_LIB = {
    "laser": { label: "Láser Estándar", icon: "🔫", desc: "Ataque lineal básico.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "fireRange", "fireRate", "burstShots", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "missile": { label: "Misil Rastreador", icon: "🚀", desc: "Proyectil autoguiado.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "fireRange", "fireRate", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1500 },
    "ice_missile": { label: "Misil de Hielo", icon: "❄️", desc: "Ralentiza al objetivo.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "fireRange", "fireRate", "slowAmount", "slowDuration", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1500 },
    "mine": { label: "Mina de Proximidad", icon: "💣", desc: "Explosivo estático.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "fireRange", "fireRate", "explosionRadius", "lifetimeMs", "deceleration", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "orbital_strike": { label: "Ataque Orbital", icon: "🌀", desc: "Círculos que giran y luego se disparan.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "orbitSpeed", "circleCount", "orbitRadius", "orbitDuration", "staticTime", "fireRate", "fireRange", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1400 },
    "aura_damage": { label: "Aura de Vacío", icon: "🔥", desc: "Daña a los jugadores cercanos continuamente.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "radius", "damage", "intervalMs", "duration", "cooldown", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "hook": { label: "Gancho Abisal", icon: "⚓", desc: "Atrae al objetivo, lo daña y lo paraliza.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "fireRange", "fireRate", "stunDuration", "pullSpeed", "postHookWaitMs", "hookMissWaitMs", "isHoming", "turnSpeed", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "cone_cast": { label: "Ataque en Cono Casteable", icon: "📐", desc: "Ataque en cono que se carga y al completarse daña/stunea.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "castTimeMs", "castInterruptible", "damage", "stunDuration", "castSpeed", "coneAngle", "fireRange", "coneFollow", "lockTimeMs", "aimDelayMs", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "bomb": { label: "Lanzador de Bombas", icon: "💣", desc: "Lanza bombas en círculo que explotan tras un retardo.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "radius", "fireRange", "bulletSpeed", "bombCount", "bombDelayMs", "fuseTimeMs", "cooldown", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "circle_cast": { label: "Explosión Circular", icon: "⭕", desc: "Ataque circular que se carga siguiendo al enemigo y explota dañando a todos.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "castTimeMs", "castInterruptible", "damage", "fireRange", "lockTimeMs", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "sleep": { label: "Sueño Inducido", icon: "💤", desc: "Duerme a los pilotos con somnolencia progresiva y un efecto de pesadilla al despertar.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "fireRange", "targetCount", "targetMode", "targetSphereColor", "duration", "slowPercentage", "slowDuration", "damagePerSecond", "nightmareMultiplier", "wakeOnDamage", "cooldown", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "reflect": { label: "Escudo Reflectante", icon: "🛡️", desc: "Devuelve daño recibido al atacante.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "duration", "reflect_mult", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "spin_ring": { label: "Giro de Lillia", icon: "🌀", desc: "Un orbe gira alrededor del enemigo. Si golpea a un jugador, le inflige daño, le da velocidad al dueño y puede aplicar slow.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "radius", "damage", "spinSpeed", "speedBuffAmount", "speedBuffDuration", "applySlow", "slowIsPercentage", "slowPercentage", "slowDuration", "duration", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "summoning": { label: "Invocación", icon: "🧟", desc: "Invoca una cantidad de esbirros de tu elección por vida o por tiempo.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "summonCount", "spawnRadius", "summonDurationMode", "summonDurationMs", "summonsList", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "survival_dome": { label: "Domo de Supervivencia", icon: "🔮", desc: "Carga un ataque masivo creando un domo seguro en una ubicacion aleatoria.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "fireRange", "safeRadius", "maxOffset", "castTimeMs", "castInterruptible", "cooldown", "damage", "postCastWaitMs", "startDelay", "debuffsList"], sound: "", soundVolumePercent: 50, soundMaxDist: 1500 },
    "ice_storm": { label: "Tormenta de Hielo", icon: "❄️", desc: "Invoca una tormenta de hielo persistente que daña y ralentiza a los jugadores en el área.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "castTimeMs", "castInterruptible", "fireRange", "radius", "lockTimeMs", "duration", "tick_interval", "damage_per_tick", "slow_amount", "slowIsPercentage", "slowDuration", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1400 },
    "worm_boomerang": { label: "Gusanos Bumerán", icon: "🪱", desc: "Lanza un abanico de gusanos que se alejan, se detienen y regresan al origen dañando.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "projectileCount", "spreadAngle", "bulletSpeed", "fireRange", "parkTimeMs", "bulletDamage", "returnDamage", "debuffsList", "cooldown", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "wind_wall": { label: "Aluvión de Viento", icon: "🌪️", desc: "El enemigo carga una pared de viento visible y, al completarla, la dispara hacia afuera: expulsa al jugador, le hace daño y puede aplicarle efectos extra configurables.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "castTimeMs", "castInterruptible", "wallStartOffset", "wallWidth", "bulletSpeed", "fireRange", "bulletDamage", "pushForce", "debuffsList", "cooldown", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "burrow": { label: "Zambullida Telúrica", icon: "🕳️", desc: "El enemigo se hunde bajo tierra, viaja en línea recta hacia un objetivo seleccionable (por proximidad, aleatorio, menos vida, más vida, mayor daño causado, mayor curación, más esferas o por color de esfera), permanece un tiempo oculto bajo tierra, muestra un círculo de aviso en el piso antes de emerger y sale rompiendo el suelo: círculo de daño único o zona persistente con su propio daño por tick + debuffs configurables.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "castTimeMs", "castInterruptible", "burrowSpeed", "fireRange", "radius", "bulletDamage", "undergroundMs", "warnTimeMs", "burstMode", "zoneDuration", "zoneTickMs", "zoneDamage", "targetMode", "targetSphereColor", "debuffsList", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1400 },
    "polymorph": { label: "Polimorfia", icon: "🗺️", desc: "Lanza proyectiles cúbicos que transforman al jugador. Configurable: cantidad, velocidad, homing, daño, duración, si bloquea movimiento/habilidades y selección de objetivo (proximidad, aleatorio, más esferas o por color de esfera).", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "bulletCount", "bulletSpeed", "fireRange", "bulletDamage", "polyDuration", "isPointAndClick", "canMove", "canUseSkills", "targetCount", "targetMode", "targetSphereColor", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "meteor": { label: "Lluvia de Meteoritos", icon: "☄️", desc: "Invocan meteoritos desde el cielo: tras un aviso en el piso, caen sobre los objetivos seleccionados, infligen daño en área y pueden aplicar debuffs configurables.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "meteorCount", "fallHeight", "fallSpeed", "meteorSize", "explosionRadius", "bulletDamage", "warnTimeMs", "targetMode", "targetSphereColor", "debuffsList", "persistentZone", "zoneDamage", "zoneTickMs", "zoneDuration", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1600 },
    "execution": { label: "Ejecución Directa", icon: "💀", desc: "Tras un tiempo de casteo, lanza una calavera inquebrantable sobre los objetivos: impacto = muerte instantánea (ignora escudo y vida).", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "castTimeMs", "castInterruptible", "targetCount", "targetMode", "targetSphereColor", "fireRange", "bulletSpeed", "isPointAndClick", "turnSpeed"], sound: "", soundVolumePercent: 50, soundMaxDist: 1500 },
    "ascension": { label: "Ascensión Telúrica", icon: "🎈", desc: "Inversa de la Zambullida: el objetivo vuela hacia el cielo tras un casteo, el área de caída se marca en el piso y al aterrizar recibe daño en el área.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "castTimeMs", "castInterruptible", "targetCount", "targetMode", "targetSphereColor", "fireRange", "radius", "bulletDamage", "airTimeMs", "warnDelayMs", "warnTimeMs"], sound: "", soundVolumePercent: 50, soundMaxDist: 1500 },
    "melee_slash": { label: "Hachazo Melee 🪓", icon: "🪓", desc: "Corte cuerpo a cuerpo instantáneo: el enemigo levanta el hacha (anticipación) y pega en el área en forma de arco o giro 360°. Pega directo, no carga un área.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "fireRange", "cooldown", "startDelay", "castTimeMs", "castInterruptible", "arcAngle", "fullCircle", "pushForce", "debuffsList"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "mega_laser": { label: "Mega Láser", icon: "🔥", desc: "Rayo grueso que requiere precarga.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "bulletDamage", "bulletSpeed", "fireRange", "beamWidth", "fireRate", "castTimeMs", "castInterruptible", "chargeTimeMs", "startDelay", "lifetimeMs", "turnSpeed", "lockTimeMs", "isHoming"], sound: "", soundVolumePercent: 50, soundMaxDist: 1400 },
    "choque_devastador": { label: "Choque Devastador", icon: "💥", desc: "El enemigo carga en línea recta dañando todo lo que embiste. Muestra un marcador direccional en el piso antes de cargar.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "damage", "range", "castTimeMs", "castInterruptible", "speed", "duration", "radius", "pushOnHit", "pushForce", "warnTimeMs", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 1400 },
    // v901.0: Bola de Fuego Dinámica - esfera solar que deambula por un área y daña por ticks
    // v901.1: atracción hacia la bola (check pullEnabled que despliega pullRadius/pullStrength/ray_damage)
    "fireball": { label: "Bola de Fuego Dinámica", icon: "☀️", desc: "Invoca una esfera de fuego tipo sol que comienza a moverse dentro de un área determinada, dañando a todo lo que toca durante su duración. Tamaño, área, daño, cadencia, duración y enfriamiento los define el Admin. Opcionalmente atrae a los jugadores que estén en su rango y les pega golpes de rayos por tick.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "startDelay", "castTimeMs", "castInterruptible", "fireRange", "cooldown", "duration", "areaRadius", "areaMode", "speed", "radius", "damage_per_tick", "tick_interval", "pullEnabled", "pullRadius", "pullStrength", "ray_damage"], sound: "", soundVolumePercent: 50, soundMaxDist: 1600 },
    // v415.0: Látigo Dominante (Whip)
    "whip_summon": { label: "Látigo Dominante", icon: "🪢", desc: "El enemigo canaliza un látigo místico que azota N veces consecutivas al objetivo a una cadencia configurable.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "castTimeMs", "castInterruptible", "fireRange", "hits", "cadence", "damage", "targetCount", "targetMode", "targetSphereColor"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    "strange_dimension": { label: "Dimensión Extraña", icon: "🌌", desc: "El enemigo abre un portal tenebroso, selecciona objetivos según la configuración de target y los transporta a una dimensión paralela violeta durante unos segundos, devolviéndolos al finalizar.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "duration", "cooldown", "targetCount", "targetMode", "targetSphereColor", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1200 },
    // v902.0: Enraizada - raíces que brotan del piso y abrazan a la nave
    "enraizada": { label: "Enraizada", icon: "🌱", desc: "Raíces que brotan del suelo y abrazan a los objetivos seleccionados: los inmovilizan durante una duración configurable (sin bloquear casteos ni skills). Opcionalmente inflige daño único al atrapar y daño por tick mientras dura el enraizamiento.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "castTimeMs", "castInterruptible", "fireRange", "trapRadius", "rootDuration", "trapDamage", "rootDps", "rootTickInterval", "targetCount", "targetMode", "targetSphereColor"], sound: "", soundVolumePercent: 50, soundMaxDist: 1400 },
    // v903.0: El Juicio del Coloso - el piloto con mayor Vida Máxima debe sostener el ancla en soledad
    "tank_judgment": { label: "El Juicio del Coloso", icon: "⚖️", desc: "El Coloso clava un ancla de energía en el suelo y convoca al piloto con mayor Vida Máxima. Ese tanque debe permanecer dentro del ancla y en soledad durante el casteo: si lo logra, paga un tributo de vida y el Coloso queda vulnerable; si falla (sale del ancla o alguien más entra), descarga una sentencia que inflige el porcentaje configurado de la Vida Máxima del tanque a toda la party.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "castTimeMs", "fireRange", "anchorMode", "randomAnchorRadius", "zoneRadius", "tankDamageMode", "tankDamageValue", "vulnerabilityDuration", "vulnerabilityMultiplier", "failDamagePercent", "castInterruptible", "requireAlone", "requireParty"], sound: "", soundVolumePercent: 50, soundMaxDist: 1600 },
    // v904.0: El Juicio del Oráculo - prueba para healers con totems
    "healer_totems": { label: "El Juicio del Oráculo", icon: "🕯️", desc: "El jefe invoca varios espantapájaros totem; uno de ellos es el Verdadero (sutilmente distinto). Todos tienen barra de vida como los players: se llena con la curación, muestra el número verde curado y su máximo se configura en AdminDash. Curar uno falso solo llena su barra: no hay castigo. El healer debe estabilizar el totem verdadero antes de que se agote el tiempo, usando solo skills, solo munición, cualquiera o ambas según se configure. Si lo logra, la party recibe una bendición; si se agota el tiempo, los totems explotan y la party sufre el castigo configurado.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "startDelay", "castTimeMs", "fireRange", "totemCount", "totemRadius", "totemMaxHp", "healSourceMode", "healRequiredMode", "healRequiredValue", "totemHealRadius", "timeLimitMs", "failMode", "failTargetCount", "failDamageMode", "failDamagePercent", "failDamageFlat", "stunDurationMs", "poisonDps", "poisonTickIntervalMs", "poisonDurationMs", "killCount", "successMode", "successValue", "buffDurationMs", "castInterruptible", "requireParty"], sound: "", soundVolumePercent: 50, soundMaxDist: 1600 }
};

// v266.230: Definición de Mecánicas de Movimiento (Cerebros)
// v900.0: sonido opcional (no todos los movimientos lo necesitan)
const DEFAULT_MOVEMENT_LIB = {
    "chase": { label: "Persecución Directa", icon: "🏃", desc: "Persigue al jugador hasta una distancia fija.", fields: ["speed", "stopDist"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "sniper": { label: "Francotirador", icon: "🎯", desc: "Mantiene una distancia segura alejándose si te acercas.", fields: ["speed", "idealDist"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "orbit": { label: "Órbita Circular", icon: "🔄", desc: "Gira alrededor del jugador constantemente.", fields: ["speed", "orbitRadius"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "charger": { label: "Embestida", icon: "⚡", desc: "Se acerca y lanza ataques de alta velocidad.", fields: ["speed", "chargeCooldown"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "zigzag": { label: "Movimiento ZigZag", icon: "↩️", desc: "Persigue al jugador zigzagueando de lado a lado.", fields: ["speed", "stopDist", "amplitude", "frequency"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "kamikaze": { label: "Kamikaze", icon: "💣", desc: "Se lanza hacia vos al bajar de HP y explota.", fields: ["activationHP", "speed", "explosionDamage", "duration", "explodeOnDeath"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "prowler": { label: "Merodeador", icon: "🐾", desc: "Movimiento de patrulla autónoma en un rango circular configurable.", fields: ["speed", "patrolRange", "changeTrigger", "changeInterval", "changeType"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "aura_speed": { label: "Aura de Impulso", icon: "🌬️", desc: "Aumenta la velocidad en un área circular.", fields: ["activationHP", "radius", "speedBonus", "duration", "cooldown", "startDelay", "affectsEnemies", "affectsBosses"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "boss": { label: "Cerebro de Boss", icon: "💀", desc: "Cerebro de Boss con fases de combate (láser, embestida y misiles).", fields: ["speed", "stopDist", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "altar_rush": { label: "Avanzar al Altar", icon: "⛩️", desc: "Avanza directamente hacia el Altar hasta la distancia de frenado.", fields: ["speed", "stopDist"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "nearest_target": { label: "Buscar Objetivo más Cercano", icon: "👁️", desc: "Detecta y persigue al objetivo más próximo (jugadores o altar) en un radio de visión en píxeles.", fields: ["speed", "stopDist", "visionRange", "targetPriority"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 }
};

// v500.0: Definición de Campos de Condiciones para Fases Dinámicas
const MOVEMENT_CONDITION_FIELDS = [
    { key: 'engagement', label: '⚡ Estado de Combate', type: 'select',
      options: [
        { value: 'idle', label: '🪫 Reposo (fuera de combate)' },
        { value: 'combat', label: '⚔️ En combate' },
        { value: 'returning', label: '↩️ Regresando al spawn' }
      ]},
    { key: 'hpPercentBelow', label: '❤️ HP por debajo de (%)', type: 'number', min: 0, max: 100 },
    { key: 'shieldPercentBelow', label: '🛡️ Escudo por debajo de (%)', type: 'number', min: 0, max: 100 },
    { key: 'timeInCombatMs', label: '⏱️ Tiempo en combate (ms)', type: 'number', min: 0 },
    { key: 'timeSinceSpawnMs', label: '🕐 Tiempo desde spawn (ms)', type: 'number', min: 0 }
];

// v266.300: Definición de Mecánicas de Defensa
const DEFAULT_DEFENSE_LIB = {
    "aura_heal": { label: "Aura Curativa", icon: "✨", desc: "Cura a los aliados cercanos continuamente.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "radius", "healAmount", "intervalMs", "duration", "cooldown", "startDelay", "affectsEnemies", "affectsBosses", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "invulnerability": { label: "Invulnerabilidad Temporal", icon: "💎", desc: "Se vuelve inmune a todo daño por un tiempo.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "duration", "cooldown", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "invisibility": { label: "Invisibilidad / Camuflaje", icon: "👤", desc: "El enemigo se vuelve invisible o camuflado.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "duration", "cooldown", "invisType", "keepAttacking", "changeSpeed", "invisSpeedMultiplier", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "boss_pillars": { label: "Pilares del Boss", icon: "🗼", desc: "Invoca pilares que lo protegen y curan hasta ser destruidos.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "pillarCount", "pillarType", "pillarHp", "pillarShield", "pillarName", "spawnRadius", "duration", "healIntervalMs", "healPercentPerTick", "healPercentPerPillarOnExpiry", "cooldown", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "boss_colors": { label: "Mecánica de Colores", icon: "🎨", desc: "El Boss y los jugadores cercanos reciben colores. Solo los del color del Boss pueden dañarlo.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "duration", "cooldown", "radius", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "boss_water_orbs": { label: "Orbes de Agua", icon: "💧", desc: "Invoca orbes que viajan al boss. Interceptarlas hace daño pero evita que el boss se cure.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "orbCount", "spawnRadius", "orbSpeed", "playerDamage", "bossHealPercent", "duration", "cooldown", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "duplicado": { label: "Duplicación Defensiva", icon: "👥", desc: "El enemigo se divide en clones que persiguen al jugador y explotan curando al original.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cloneCount", "cloneSpeed", "cloneDuration", "cloneExplodeOnExpiry", "spawnRadius", "cooldown", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "wall_dome": { label: "Muro de Energía", icon: "🌐", desc: "Crea una cúpula protectora que bloquea proyectiles del exterior.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "duration", "radius", "startDelay", "castTimeMs", "castInterruptible"], sound: "", soundVolumePercent: 50, soundMaxDist: 1000 },
    "reflect": { label: "Escudo Reflectante", icon: "🛡️", desc: "Devuelve daño recibido al atacante.", fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "duration", "reflect_mult", "startDelay"], sound: "", soundVolumePercent: 50, soundMaxDist: 800 },
    "shield_steal": { 
        label: "Robador de Escudo", 
        icon: "💠", 
        desc: "Dispara un proyectil celestial que se vincula al jugador impactado, robándole escudo por ticks y transfiriéndose al enemigo.", 
        fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "fireRange", "bulletSpeed", "duration", "startDelay", "stealMode", "stealAmount", "stealIntervalMs", "targetMode", "targetSphereColor", "giveToEnemy", "bulletDamage", "isPointAndClick", "castTimeMs", "castInterruptible"],
        sound: "", soundVolumePercent: 50, soundMaxDist: 1200
    },
    "life_steal": { 
        label: "Robador de Vida", 
        icon: "💚", 
        desc: "Igual que el Robador de Escudo pero roba VIDA al jugador por ticks y se la transfiere al enemigo. Aros y números en verde.", 
        fields: ["activationMode", "activationHPs", "activationIntervalMs", "cooldown", "fireRange", "bulletSpeed", "duration", "startDelay", "stealMode", "stealAmount", "stealIntervalMs", "targetMode", "targetSphereColor", "giveToEnemy", "bulletDamage", "isPointAndClick", "castTimeMs", "castInterruptible"],
        sound: "", soundVolumePercent: 50, soundMaxDist: 1200
    },
    "strange_dimension": { 
        label: "Dimensión Extraña", 
        icon: "🌌", 
        desc: "El enemigo abre un portal tenebroso, selecciona objetivos según la configuración de target y los transporta a una dimensión paralela violeta durante unos segundos, devolviéndolos al finalizar.", 
        fields: ["activationMode", "activationHPs", "activationIntervalMs", "duration", "cooldown", "targetCount", "targetMode", "targetSphereColor", "startDelay", "castTimeMs", "castInterruptible"], 
        sound: "", soundVolumePercent: 50, soundMaxDist: 1200 
    },
    "sobrecarga": {
        label: "Sobrecarga",
        icon: "⚡",
        desc: "Acumula energía verde (casteo) y al completarse detona una explosión verde que cura al enemigo (y opcionalmente a aliados en rango). Con el checkbox activo la explosión también daña a los jugadores cercanos.",
        fields: ["activationMode", "activationHPs", "activationIntervalMs", "startDelay", "castTimeMs", "castInterruptible", "healMode", "healAmount", "healAlliesEnabled", "healRange", "affectsEnemies", "affectsBosses", "damageEnabled", "explosionRadius", "damage", "cooldown"],
        sound: "", soundVolumePercent: 50, soundMaxDist: 1200
    }
};

// v266.300: Definición de Mecánicas de Ambiente (Hazards)
let AMMO_MECH_LIB = {
    "bleed": { label: "Sangrado", icon: "🩸", desc: "Daño por segundo durante un tiempo.", fields: ["damagePerSecond", "duration"] },
    "poison": { label: "Veneno", icon: "🤢", desc: "Daño por segundo durante un tiempo.", fields: ["damagePerSecond", "duration"] },
    "stun": { label: "Parálisis", icon: "⚡", desc: "Inmoviliza al objetivo.", fields: ["duration", "chance"] },
    "slow": { label: "Ralentización", icon: "🐢", desc: "Reduce la velocidad del objetivo.", fields: ["duration", "amount"] },
    "silence": { label: "Silencio", icon: "🔇", desc: "Silencia habilidades y ataques del objetivo.", fields: ["duration"] },
    "heal": { label: "Curación", icon: "💚", desc: "Restaura vida en base al daño causado.", fields: ["healPctPvE", "healPctVictimPvP", "healPctAttackerPvP"] },
    "siphon": { label: "Robo de Vida", icon: "🧛", desc: "Absorbe un porcentaje del daño causado como vida.", fields: ["siphonPct"] },
    "speed_buff": { label: "Aumento de Velocidad", icon: "⚡", desc: "Otorga velocidad de movimiento acumulable al impactar.", fields: ["speedBuffPct", "speedBuffDurationMs", "speedBuffMaxStacks"] },
    "area": { label: "Daño de Área", icon: "💥", desc: "Explota al impactar.", fields: ["damagePerSecond", "radius"] }
};

window.AMMO_NAMES = {
    laser: "Láser",
    missile: "Misil",
    mine: "Mina",
    melee: "Melee",
    heal: "Curativa",
    siphon: "Robo de Vida",
    emp: "Pulso EMP",
    electron: "Electrón"
};

window.AMMO_ICONS = {
    laser: "🔫",
    missile: "🚀",
    mine: "💣",
    melee: "👊",
    heal: "💚",
    siphon: "🧛",
    emp: "⚡",
    electron: "⚛️"
};

window.AMMO_GAME_ICONS = {
    laser: "res://assets/Municiones/Iconos/laser/Laser.png",
    missile: "res://assets/Municiones/Iconos/missile/Missile.png",
    mine: "res://assets/Municiones/Iconos/mine/Mine.png",
    melee: "res://assets/Municiones/Iconos/melee/Melee.png",
    heal: "res://assets/Municiones/Iconos/heal/Heal.png",
    siphon: "res://assets/Municiones/Iconos/siphon/Siphon.png",
    emp: "res://assets/Municiones/Iconos/emp/Emp.png",
    electron: "res://assets/Municiones/Iconos/electron/Electron.png"
};

window.AMMO_COLORS = {
    laser: "#00d2ff",
    missile: "#ff5500",
    mine: "#ffe031",
    melee: "#ff9f0a",
    heal: "#30d158",
    siphon: "#bf5af2",
    emp: "#5e5ce6",
    electron: "#64d2ff"
};

let AMBIENCE_LIB = {
    "radiation": { label: "Radiación", icon: "☢️", desc: "Daño constante por intervalos de tiempo.", fields: ["damage", "intervalMs"] },
    "nebula": { label: "Nebulosa", icon: "🌫️", desc: "Efecto de slow ambiental.", fields: ["slowPercentage", "visibility"] },
    "gravity": { label: "Gravedad Alta", icon: "🪐", desc: "Reduce la velocidad de dash.", fields: ["dashPenalty"] },
    "extreme_aggression": { 
        label: "Agresividad Extrema", 
        icon: "👹", 
        desc: "Enemigos acechan a toda distancia y con stats potenciados.", 
        fields: ["damageMult", "speedMult", "healthMult", "respawnSpeedBonus"] 
    },
    "vortex_hazard": {
        label: "Vórtices de Acecho",
        icon: "🌪️",
        desc: "Crea vórtices debajo de los jugadores que los succionan y dañan.",
        fields: ["spawnInterval", "duration", "pullForce", "damage", "damageInterval", "radius"]
    },
    "blindness_hazard": {
        label: "Ceguera de Vacío",
        icon: "👁️‍🗨️",
        desc: "Oscurece la pantalla de todos los jugadores periódicamente.",
        fields: ["spawnInterval", "duration", "radius"]
    },
    "interferencia_hazard": {
        label: "Interferencia de Vacío",
        icon: "📡",
        desc: "Bloquea los slots de combate y genera estática visual.",
        fields: ["spawnInterval", "duration", "shakeIntensity", "staticIntensity"]
    },
    "freeze_hazard": {
        label: "Congelación de Vacío",
        icon: "❄️",
        desc: "Ralentiza a los jugadores y tiñe el mapa de blanco.",
        fields: ["spawnInterval", "duration", "slowPercentage", "slowFixed"]
    },
    "multiplicador": {
        label: "Multiplicador",
        icon: "🧬",
        desc: "Multiplica la vida, escudo, velocidad y daño de los enemigos.",
        fields: ["multiplier"]
    },
    "healing_penalty": {
        label: "Penalizador de Curación",
        icon: "💉",
        desc: "Inhibe o reduce las curaciones de vida recibidas (porcentual o fija).",
        fields: ["penaltyPercentage", "penaltyFixed"]
    }
};

const DEFAULT_HOUSING_CONFIG = {
    levelRequired: 5,
    cost: 10000,
    currency: "hubs",
    gridSize: 10,
    placeableItems: [
        { id: "chair", name: "Silla Metálica", cost: 200, currency: "hubs", model: "res://assets/3d/chair.glb" },
        { id: "table", name: "Mesa de Hangar", cost: 500, currency: "hubs", model: "res://assets/3d/table.glb" },
        { id: "light", name: "Pilar de Luz", cost: 800, currency: "hubs", model: "res://assets/3d/light.glb", isLight: true },
        { id: "plant", name: "Holo-Planta", cost: 300, currency: "hubs", model: "res://assets/3d/plant.glb" },
        { id: "terminal", name: "Terminal de Datos", cost: 1500, currency: "ohcu", model: "res://assets/3d/terminal.glb" }
    ]
};

const DEFAULT_MARKET_CONFIG = {
    enabled: true,
    accessZoneId: 1,
    listingDurationHours: 48,
    expiryCheckIntervalMs: 60000,
    cacheRefreshIntervalMs: 300000,
    maxActiveListingsPerPlayer: 10,
    sellTaxPercent: 5,
    listingFeeHubs: 0,
    listingFeeOhcu: 0,
    minPriceHubs: 10,
    maxPriceHubs: 0,
    minPriceOhcu: 1,
    maxPriceOhcu: 0,
    blockedItemIds: [],
    allowSelfBuy: false
};

const DEFAULT_QUESTS_CONFIG = [
    {
        id: "quest_1",
        name: "El Despertar del Piloto",
        desc: "Derrota a 5 enemigos regulares para demostrar tu valía en órbita.",
        type: "story",
        targetType: "kill",
        targetId: "1",
        targetAmount: 5,
        reward: {
            exp: 500,
            hubs: 1000,
            ohcu: 5,
            items: [],
            unlocks: []
        }
    }
];

const DEFAULT_QUESTS_GLOBAL_CONFIG = {
    maxActiveQuests: 3
};

// v600.0: Tipos de desbloqueos otorgables como recompensa de misión
const UNLOCK_TYPES_LIB = {
    "map": { label: "🗺️ Portal / Sector", desc: "Habilita el acceso a un mapa" },
    "item": { label: "🔫 Ítem / Arma", desc: "Permite equipar y usar un objeto" },
    "skill": { label: "✨ Habilidad", desc: "Permite usar una habilidad" },
    "talent": { label: "⭐ Talento", desc: "Permite invertir puntos en un talento" },
    "generic": { label: "🔧 Genérico", desc: "Clave personalizada para mecánicas futuras" }
};

// v600.0: Talentos que inician bloqueados y solo se desbloquean por misión
const DEFAULT_TALENTS_LOCKED_CONFIG = [];

const DEFAULT_RANKING_CONFIG = {
    categories: [
        {
            id: "monsters_killed",
            name: "Monstruos Matados",
            icon: "👾",
            resetInterval: "weekly",
            rewards: [
                { rank: 1, hubs: 50000, ohcu: 100, exp: 10000, bpExp: 5000, items: [] },
                { rank: 2, hubs: 25000, ohcu: 50, exp: 5000, bpExp: 2500, items: [] },
                { rank: 3, hubs: 10000, ohcu: 25, exp: 2500, bpExp: 1000, items: [] }
            ]
        },
        {
            id: "events_completed",
            name: "Eventos Completados",
            icon: "🎯",
            resetInterval: "monthly",
            rewards: [
                { rank: 1, hubs: 100000, ohcu: 200, exp: 20000, bpExp: 10000, items: [] },
                { rank: 2, hubs: 50000, ohcu: 100, exp: 10000, bpExp: 5000, items: [] },
                { rank: 3, hubs: 25000, ohcu: 50, exp: 5000, bpExp: 2500, items: [] }
            ]
        },
        {
            id: "level",
            name: "Nivel Alcanzado",
            icon: "⭐",
            resetInterval: "never",
            rewards: [
                { rank: 1, hubs: 200000, ohcu: 500, exp: 50000, bpExp: 25000, items: [] },
                { rank: 2, hubs: 100000, ohcu: 250, exp: 25000, bpExp: 10000, items: [] },
                { rank: 3, hubs: 50000, ohcu: 100, exp: 10000, bpExp: 5000, items: [] }
            ]
        }
    ]
};

const DEFAULT_TUTORIAL_CONFIG = {
    enabled: true,
    companionName: "K.O.B.I.",
    companionTitle: "Asistente Táctico Orbital",
    companionGlb: "",
    companionScale: 1.0,
    companionRotY: 0,
    companionOffsetY: 0.0,
    skipDelaySeconds: 2.0,
    showOnFirstLogin: true,
    allowReplayFromMenu: true,
    steps: [
        {
            id: "welcome",
            title: "Bienvenida al Sector",
            hidden: false,
            trigger: "on_login",
            dialogue: "¡Hola, piloto! Soy K.O.B.I., tu asistente orbital. Te voy a explicar paso a paso todos los sistemas de tu nave para que domines la galaxia.",
            emotion: "happy",
            actionLabel: "Listo para despegar",
            highlightHud: ""
        },
        {
            id: "life_and_death",
            title: "Vida, Escudo y Muerte",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Lo primero que tenés que saber: arriba de tu nave y de tus rivales vas a ver dos barras. La barra azul es el Escudo (absorbe daño primero y se regenera fuera de combate) y la barra verde es la Vida. Si tu barra de Vida llega a 0, morís. De la misma forma, si bajás a 0 la Vida de un enemigo, Jefe o rival, lo derrotás y obtenés recompensas.",
            emotion: "explain",
            actionLabel: "Entendido",
            highlightHud: ""
        },
        {
            id: "camera_modes",
            title: "Tipos de Cámaras (O)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Antes de despegar, elegí la vista que más te guste presionando la tecla O para alternar entre 3 modos de cámara: Cámara Fija (centrada en tu nave), Cámara Libre (podés desplazarla por el mapa) y Cámara 3D + Seguimiento. Además podés rotar la vista arrastrando con click izquierdo y hacer zoom con la rueda.",
            emotion: "explain",
            actionLabel: "Entendido",
            highlightHud: ""
        },
        {
            id: "movement",
            title: "Propulsores y Navegación",
            hidden: false,
            trigger: "player_move",
            dialogue: "Hacé click derecho en cualquier punto del mapa (o usá el joystick táctil en móvil) para pilotar tu nave. Si querés frenar en seco, presioná la tecla S. ¡Completá ambos objetivos!",
            emotion: "explain",
            actionLabel: "Mové tu nave",
            highlightHud: "",
            objectives: [
                { trigger: "player_move", label: "Mové tu nave (Click derecho en el mapa o joystick)" },
                { trigger: "player_stop", label: "Frená en seco presionando la tecla S" }
            ]
        },
        {
            id: "hud_panels_eye",
            title: "Mini Íconos y Ojito de Paneles",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En la barra de mini íconos podés abrir tus menús rápido, colapsarla con el botón de flecha para ganar espacio y usar el botón del Ojito (👁️) para activar o desactivar paneles del HUD como el Minimapa, Chat, Escuadrón, Métricas de Combate, FPS/MS y Marco de Objetivo.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: "ControlBar"
        },
        {
            id: "chat_system",
            title: "Chat y Canales (ENTER)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Para comunicarte con otros pilotos, presioná ENTER para abrir o enviar mensajes en la ventana de Chat. Podés elegir el canal (LOCAL, GLOBAL, EQUIPO o CLAN) desde el selector, y enviar susurros privados escribiendo /w NombreJugador mensaje.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: "ChatUI"
        },
        {
            id: "minimap_sector",
            title: "Minimapa y Mapa del Sector (TAB)",
            hidden: false,
            trigger: "open_sector_map",
            dialogue: "Abajo a la derecha tenés el Minimapa: podés hacer click derecho directo ahí para viajar en autopiloto. Con la tecla TAB abrís el mapa completo del sector actual, donde ves portales, recursos y tu posición. ¡Presioná TAB para verlo!",
            emotion: "explain",
            actionLabel: "Abrí el Mapa (TAB)",
            highlightHud: "RadarWindow"
        },
        {
            id: "vision_fog",
            title: "Visión y Niebla de Guerra",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Las zonas oscuras del mapa están cubiertas por Niebla de Guerra. Tu nave tiene un radio de Visión (que podés ampliar con equipamiento, esferas y talentos): todo lo que entra en tu alcance o el de tus aliados despeja la niebla, revela enemigos y queda guardado en tu cuenta.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: "RadarWindow"
        },
        {
            id: "galaxy_warp",
            title: "Navegación Galáctica (M) y Tipos de Zonas",
            hidden: false,
            trigger: "open_map",
            dialogue: "Con la tecla M abrís Navegación Galáctica para ver sectores, nivel recomendado y hacer salto espacial (o cruzar portales con ESPACIO). Tipos de zona:\n• Zona Segura: sin combate, con Crafteo, Baúl y Mercado.\n• Zona Tranquila (PvP Opcional): activás/desactivás combate con Z y NO perdés tus ítems al morir.\n• PvP Obligatorio: combate siempre activo.\n• Pérdida Parcial: al morir perdés el botín de tu Inventario (cae en un cofre), pero conservás tu equipo puesto.\n• Pérdida Total: perdés botín + equipo puesto.\n• INFIERNO: perdés todo y tu nave es destruida.\n¡Abrí el mapa con M!",
            emotion: "alert",
            actionLabel: "Abrí Navegación (M)",
            highlightHud: ""
        },
        {
            id: "ambience",
            title: "Peligros y Mecánicas de Ambiente",
            hidden: false,
            trigger: "manual_next",
            dialogue: "¡Mantenete alerta al explorar sectores avanzados! Algunos mapas tienen mecánicas de ambiente activas como Radiación (daño continuo), Nebulosa (ralentiza tu nave), Gravedad Alta, Vórtices que succionan, Ceguera, Interferencia o Congelación. Revisá siempre las alertas al entrar.",
            emotion: "alert",
            actionLabel: "Entendido",
            highlightHud: ""
        },
        {
            id: "combat",
            title: "Combate y Municiones",
            hidden: false,
            trigger: "player_fire",
            dialogue: "Hacé click izquierdo sobre un enemigo para fijarlo como objetivo. Usá A para tu ataque básico, Q / W / E para disparar tus municiones (Láser, Misiles, Minas) o tocá los botones de la barra inferior. ¡Realizá un disparo ahora!",
            emotion: "alert",
            actionLabel: "Realizá un disparo",
            highlightHud: "Skills"
        },
        {
            id: "skills_passives",
            title: "Habilidades, Esferas y Pasivas",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En los slots E / R / D / F equipás Esferas de ataque, defensa, utilidad o curación, y en la tecla 1 tu habilidad Definitiva. Además, en Logística (F1) podés cambiar el estilo de tu ataque básico y equipar una Pasiva Única que potencia tu combate.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: "Skills"
        },
        {
            id: "skill_tooltips",
            title: "Info Rápida de Ataques y Skills",
            hidden: false,
            trigger: "manual_next",
            dialogue: "¿No recordás qué hace una habilidad o munición? Dejá el cursor (la manito) durante 2 segundos arriba de cualquier cuadrito de la barra inferior —Ataque Básico (A), Municiones (Q / W), Definitiva (1) o Esferas (E / R / D / F)— y vas a ver un resumen breve con su daño, alcance, enfriamiento y si tu ataque básico tiene una Pasiva equipada.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: "Skills"
        },
        {
            id: "combos",
            title: "Combos y Sinergias (K)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Al usar tus habilidades en combate acumulás cargas especiales que activan Combos y Sinergias con daño o efectos extra. Presioná la tecla K cuando quieras ver qué combos tenés disponibles y cómo cargarlos.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "status_effects",
            title: "Estados Alterados (Debuffs y Buffs)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En combate podés recibir o aplicar estados alterados (visibles en Estados Activos):\n• Slow: reduce tu velocidad.\n• Congelación (Freeze): frena drásticamente tu movilidad.\n• Enraizado (Root): no podés moverte, pero sí disparar y usar skills.\n• Aturdimiento (Stun): te incapacita por completo.\n• Silencio: bloquea disparos y habilidades.\n• Sangrado y Veneno: daño continuo por segundo.\n• Miedo (Fear): huís sin control.\n• Provocación: te obliga a atacar al provocador.\n• Polimorfia: transforma tu nave.\n• Vulnerable: recibís más daño.\nTambién existen Buffs positivos como Curación, Turbo, Reflejo, Sigilo e Invulnerabilidad.",
            emotion: "alert",
            actionLabel: "Entendido",
            highlightHud: ""
        },
        {
            id: "equipment_logistics",
            title: "Equipamiento (V) y Logística (F1)",
            hidden: false,
            trigger: "open_inventory",
            dialogue: "Presioná V para abrir Equipamiento: ahí equipás Armas, Escudos, Motores, Extras, Expansores de Slots y cambiás de Nave. Con F1 abrís Logística para usar la Tienda, Crafteo y Esferas. ¡Abrí ambas ventanas para continuar!",
            emotion: "explain",
            actionLabel: "Abrí Equipamiento (V)",
            highlightHud: "ControlBar",
            objectives: [
                { trigger: "open_inventory", label: "Abrí tu Equipamiento (tecla V)" },
                { trigger: "open_logistics", label: "Abrí Logística / Tienda / Crafteo (tecla F1)" }
            ]
        },
        {
            id: "loot_chests",
            title: "Cofres de Botín y Probabilidades",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Al derrotar enemigos o Jefes pueden soltar un Cofre de Botín según su probabilidad de drop y el multiplicador del sector. ¿Querés ver esa probabilidad? Fijá un enemigo con click izquierdo y presioná la tecla Y para ver su % de Drop de Cofre y recompensas. Para recogerlo, acercate al cofre, presioná ESPACIO (o clic) y reclamá los ítems antes de que expire el cofre y siempre que tengas espacio en el inventario.",
            emotion: "happy",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "resource_gathering",
            title: "Sistema de Recolección",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En los mapas vas a encontrar nodos de recursos especiales. Acercate al nodo y presioná ESPACIO (o el botón de acción) para iniciar la canalización de recolección: quedate cerca sin interrumpir el proceso hasta completarlo. Los materiales obtenidos van directo a tu Inventario y sirven para Crafteo y Misiones.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "crafting",
            title: "Sistema de Crafteo (F1)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "Dentro de Logística (tecla F1), en la pestaña Crafteo (habilitada en Zona Segura), podés fabricar armas, escudos, motores, expansores de slots y nuevas naves. Recolectá materiales en los mapas o derrotando enemigos y Jefes para completar tus recetas.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "vault_and_slots",
            title: "Baúl Seguro y Slots (Inventario/Baúl)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En Zona Segura (Lobby), acercate al Baúl y presioná ESPACIO para abrir tu almacenamiento personal: todo lo guardado en el Baúl queda 100% protegido aunque mueras en zonas con pérdida de botín. Tu Inventario inicia con 30 slots y el Baúl en pestañas de 30 slots; desde el Baúl podés ampliar tu espacio con [+] AÑADIR SLOT (Inventario) o [+] DESBLOQUEAR PESTAÑA (Baúl).",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "marketplace",
            title: "Mercado Galáctico (Subastas)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En Zona Segura (Lobby), acercate al Mercado y presioná ESPACIO para abrir la Casa de Subastas Galáctica. Podés buscar por categoría y comprar equipo, recursos o munición a otros jugadores usando HUBS u OHCU, o publicar tus propios ítems eligiendo cantidad, moneda y precio (con tasa de publicación e impuesto de venta). Retirá compras y ganancias desde el Buzón del Mercado.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "direct_trade",
            title: "Comercio Directo entre Pilotos",
            hidden: false,
            trigger: "manual_next",
            dialogue: "¿Querés intercambiar ítems cara a cara con otro jugador? Acercate a su nave en el mismo sector (a menos de 500 px) y usá cualquiera de estas dos formas:\n1) Presioná ESC → INVITAR A COMERCIAR (CLIC) y hacé click izquierdo sobre el piloto iluminado (o click derecho para cancelar).\n2) O escribí /trade NombrePiloto en el chat.\nCuando acepte, ambos ponen ítems en la mesa y el intercambio solo se completa cuando los dos presionan Confirmar.",
            emotion: "happy",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "stats_character",
            title: "Estadísticas del Piloto (C)",
            hidden: false,
            trigger: "open_stats",
            dialogue: "Presionando la tecla C abrís Estadísticas del Piloto: ahí podés revisar en vivo tu Vida, Escudo, Regeneración, Daño, Probabilidad y Daño Crítico, Velocidad, Visión y todas las mejoras sumadas de tu equipo y talentos. ¡Abrilo con C!",
            emotion: "explain",
            actionLabel: "Abrí Estadísticas (C)",
            highlightHud: ""
        },
        {
            id: "progression",
            title: "Formas de Progresión",
            hidden: false,
            trigger: "manual_next",
            dialogue: "¿Cómo te hacés más fuerte en Descon? Tenés varias vías de progresión:\n1. Experiencia y Niveles: matá enemigos/Jefes y completá misiones para subir de nivel.\n2. Equipamiento (V) y Crafteo (F1): mejorá Armas, Escudos, Motores, Expansores de Slots y conseguí mejores Naves.\n3. Esferas, Definitiva y Pasiva Única (F1).\n4. Árbol de Talentos (T): mejoras permanentes.\n5. Misiones (L) y Pase de Batalla (F4): ganá HUBS, OHCU, ítems y desbloqueos.",
            emotion: "happy",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "currencies",
            title: "Monedas del Universo: HUBS y OHCU",
            hidden: false,
            trigger: "manual_next",
            dialogue: "En Descon existen dos monedas principales (si pasás el cursor sobre su ícono ves cuál es):\n• 🟡 HUBS: moneda base para munición, compras iniciales en Tienda (F1), crafteo, saltos espaciales (M) y comercio.\n• 💎 OHCU: moneda avanzada para naves, equipamiento superior, esferas, expansores y subastas.\n¿Cómo conseguirlas? Derrotando enemigos y Jefes, completando Misiones (L), avanzando en el Pase de Batalla (F4), participando en Eventos/Modos (Extracción, Altar, Arenas, Rankings) o vendiendo ítems en el Mercado.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "talents_quests",
            title: "Talentos (T) y Misiones (L)",
            hidden: false,
            trigger: "open_talents",
            dialogue: "Cada vez que subís de nivel ganás puntos para el Árbol de Talentos (tecla T), dividido en Ingeniería, Combate y Ciencia (vida, daño, velocidad, visión y más). Y con la tecla L abrís tus Misiones para ganar recompensas y desbloqueos.",
            emotion: "explain",
            actionLabel: "Abrí Talentos y Misiones",
            highlightHud: "",
            objectives: [
                { trigger: "open_talents", label: "Abrí el Árbol de Talentos (tecla T)" },
                { trigger: "open_quests", label: "Abrí tu Diario de Misiones (tecla L)" }
            ]
        },
        {
            id: "inspect",
            title: "Inspeccionar Objetivos (Y)",
            hidden: false,
            trigger: "manual_next",
            dialogue: "¿Querés conocer los datos de otro piloto, un enemigo o un Jefe? Fijalo haciendo click izquierdo encima y presioná la tecla Y para abrir Inspeccionar: ahí podés ver su vida, escudo, equipamiento, habilidades, ataque básico y su pasiva activa.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "party",
            title: "Escuadrón / Party (P)",
            hidden: false,
            trigger: "open_party",
            dialogue: "Volar en Escuadrón te permite cazar en grupo. Presioná la tecla P para abrir el menú de Escuadrón (o escribí /party NombrePiloto en el chat): podés crear un grupo, invitar pilotos cercanos, ver su estado en vivo en el HUD y coordinar objetivos. ¡Abrí Escuadrón con P!",
            emotion: "happy",
            actionLabel: "Abrí Escuadrón (P)",
            highlightHud: "PartyHUD"
        },
        {
            id: "clan",
            title: "Clan y Flota (G)",
            hidden: false,
            trigger: "open_clan",
            dialogue: "Si buscás una comunidad estable, presioná la tecla G para abrir el panel de Clan: podés fundar tu propio Clan o solicitar ingreso a uno existente, gestionar rangos de flota, ver miembros conectados y usar el chat de Clan. ¡Abrí Clan con G!",
            emotion: "happy",
            actionLabel: "Abrí Clan (G)",
            highlightHud: ""
        },
        {
            id: "settings_and_performance",
            title: "Configuraciones, Bindeo y Rendimiento",
            hidden: false,
            trigger: "manual_next",
            dialogue: "¡Último paso! Presionando ESC → Configuraciones podés personalizar TODO: bindear/reasignar todas las teclas a tu gusto (y botones del mouse), ajustar la Calidad Gráfica (Baja/Media/Alta, Escala 3D, FPS, estrellas, efectos del cielo, nombres/barras y HUD) y la Calidad Sonora (volumen independiente de Música y SFX).{PLATFORM_SETTINGS_GUIDE}\n\nPodés repasar esta guía cuando quieras desde ESC → Guía / Tutorial. ¡Buen vuelo, piloto!",
            emotion: "celebrate",
            actionLabel: "Finalizar Guía",
            highlightHud: ""
        }
    ]
};
