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
            trigger: "on_login",
            dialogue: "¡Hola, piloto! Soy K.O.B.I., tu asistente orbital. Te voy a explicar paso a paso todos los sistemas de tu nave para que domines la galaxia.",
            emotion: "happy",
            actionLabel: "Listo para despegar",
            highlightHud: ""
        },
        {
            id: "movement",
            title: "Propulsores y Navegación",
            trigger: "player_move",
            dialogue: "Hacé click derecho en cualquier punto del mapa (o usá el joystick táctil en móvil) para pilotar tu nave. Si querés frenar en seco, presioná la tecla S. ¡Probá moverte ahora!",
            emotion: "explain",
            actionLabel: "Mové tu nave",
            highlightHud: ""
        },
        {
            id: "minimap_fog",
            title: "Minimapa (TAB) y Niebla de Guerra",
            trigger: "open_sector_map",
            dialogue: "Abajo a la derecha tenés el Minimapa: podés hacer click derecho directo ahí para viajar en autopiloto. Con la tecla TAB abrís el mapa completo del sector. Las zonas oscuras tienen Niebla de Guerra: se despejan a medida que explorás y tu progreso queda guardado. ¡Presioná TAB para verlo!",
            emotion: "explain",
            actionLabel: "Abrí el Mapa (TAB)",
            highlightHud: "RadarWindow"
        },
        {
            id: "galaxy_warp",
            title: "Navegación Galáctica y Saltos (M)",
            trigger: "open_map",
            dialogue: "Con la tecla M abrís la Navegación Galáctica. Desde ahí ves todos los sectores del universo, el nivel recomendado y el costo para hacer un salto espacial directo a otro mapa (también podés viajar cruzando los portales con ESPACIO). ¡Abrilo con M!",
            emotion: "explain",
            actionLabel: "Abrí Navegación (M)",
            highlightHud: ""
        },
        {
            id: "ambience",
            title: "Peligros y Mecánicas de Ambiente",
            trigger: "manual_next",
            dialogue: "¡Mantenete alerta al cambiar de sector! Muchos mapas tienen mecánicas de ambiente activas como Radiación (daño continuo), Nebulosa (ralentiza tu nave), Gravedad Alta, Vórtices que te succionan, Ceguera, Interferencia o Congelación. Revisá siempre las alertas al entrar.",
            emotion: "alert",
            actionLabel: "Entendido",
            highlightHud: ""
        },
        {
            id: "combat",
            title: "Combate, Municiones y Esferas",
            trigger: "player_fire",
            dialogue: "Hacé click izquierdo sobre un enemigo para fijarlo como objetivo. Usá A para ataque básico, Q / W / E para municiones, 1 para tu habilidad Definitiva y E / R / D / F para tus esferas (o tocá los botones de la barra inferior). ¡Realizá un disparo ahora!",
            emotion: "alert",
            actionLabel: "Realizá un disparo",
            highlightHud: "Skills"
        },
        {
            id: "inspect",
            title: "Inspeccionar Objetivos (Y)",
            trigger: "manual_next",
            dialogue: "¿Querés revisar las estadísticas, vida o equipamiento de otro piloto, un enemigo o un Jefe? Fijalo haciendo click izquierdo encima y presioná la tecla Y para abrir la ventana de Inspección.",
            emotion: "explain",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "inventory_quests",
            title: "Inventario (V), Talentos y Misiones (L)",
            trigger: "open_inventory",
            dialogue: "Presioná V (o usá la barra de íconos) para abrir tu Inventario y Hangar: ahí equipás armas, escudos, motores, naves y crafteo. Además, con T abrís Talentos y con L tus Misiones activas. ¡Abrí el Inventario con V!",
            emotion: "explain",
            actionLabel: "Abrí Inventario (V)",
            highlightHud: "ControlBar"
        },
        {
            id: "social_clan_party",
            title: "Escuadrón (P) y Clan (G)",
            trigger: "manual_next",
            dialogue: "Volar en equipo te da ventaja. Presioná P para abrir Escuadrón e invitar pilotos a cazar juntos compartiendo objetivos cercanos. Presioná G para abrir el panel de Clan: podés crear o unirte a una flota, chatear y coordinar batallas.",
            emotion: "happy",
            actionLabel: "Siguiente",
            highlightHud: ""
        },
        {
            id: "complete",
            title: "¡Listo para el Combate!",
            trigger: "manual_next",
            dialogue: "¡Excelente trabajo, piloto! Ya dominás todos los controles principales. Si en algún momento querés repasar esta guía, podés volver a abrirla desde el menú ESC → Guía / Tutorial.",
            emotion: "celebrate",
            actionLabel: "Finalizar Guía",
            highlightHud: ""
        }
    ]
};
