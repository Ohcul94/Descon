/**
 * basicAttackConfig.js
 * Fuente de verdad de defaults y sanitización para el Sistema de Ataques Básicos y Pasivas Únicas.
 * Todos los parámetros aquí definidos se pueden sobrescribir desde Server/config.json vía AdminDash.
 */

const BASIC_PASSIVE_TRIGGERS = {
    on_hit: { label: 'Al impactar (cualquier golpe)' },
    every_n_hits: { label: 'Cada N impactos básicos' },
    on_finisher: { label: 'En el Remate (último golpe del combo)' },
    on_kill: { label: 'Al eliminar un objetivo con básico' },
    while_moving: { label: 'Al impactar en movimiento' },
    on_crit: { label: 'En golpe crítico' },
    target_shielded: { label: 'Objetivo con escudo activo' },
    target_low_hp: { label: 'Objetivo con poca vida (%)' }
};

const BASIC_PASSIVE_EFFECTS_LIB = {
    refresh_charge_pools: {
        label: 'Mantener / Refrescar Cargas de Combos',
        icon: '⏳',
        desc: 'Extiende o reinicia el temporizador de tus pools de cargas activos sin consumirlos.',
        fields: ['poolId', 'resetDuration', 'bonusMs']
    },
    generate_charge_pool: {
        label: 'Generar Cargas en Pool',
        icon: '⚡',
        desc: 'Genera cargas acumulables hacia un pool de combo configurable.',
        fields: ['poolId', 'stacks', 'durationMs']
    },
    cdr_spheres: {
        label: 'Reducir Cooldown de Esferas',
        icon: '🌀',
        desc: 'Reduce el tiempo de recarga restante de tus habilidades de esfera (y opcionalmente Definitiva).',
        fields: ['refundMs', 'includeUltimate']
    },
    cdr_ammo: {
        label: 'Reducir Cooldown de Municiones (Q/W)',
        icon: '🔫',
        desc: 'Reduce el tiempo de recarga restante de tus municiones equipadas.',
        fields: ['refundMs']
    },
    shield_restore: {
        label: 'Restaurar Escudo',
        icon: '🛡️',
        desc: 'Recupera un porcentaje de escudo máximo más un valor plano.',
        fields: ['pct', 'flat']
    },
    hp_heal: {
        label: 'Curar Vida / Sifón',
        icon: '💚',
        desc: 'Cura vida según un porcentaje del daño infligido, porcentaje de vida máxima o valor plano.',
        fields: ['dmgPct', 'maxHpPct', 'flat']
    },
    speed_buff: {
        label: 'Impulso de Velocidad Acumulable',
        icon: '💨',
        desc: 'Otorga velocidad de movimiento porcentual acumulable durante unos segundos.',
        fields: ['speedPct', 'durationMs', 'maxStacks']
    },
    attack_speed_ramp: {
        label: 'Frenesí de Cadencia Básica',
        icon: '🔥',
        desc: 'Reduce progresivamente el enfriamiento del ataque básico con cada carga.',
        fields: ['fireRatePct', 'durationMs', 'maxStacks']
    },
    apply_vulnerable: {
        label: 'Aplicar Vulnerabilidad',
        icon: '💔',
        desc: 'Marca al objetivo para que reciba daño aumentado de todas las fuentes.',
        fields: ['vulnPct', 'durationMs']
    },
    apply_slow: {
        label: 'Ralentizar Objetivo',
        icon: '❄️',
        desc: 'Reduce la velocidad de movimiento del objetivo impactado.',
        fields: ['slowPct', 'durationMs']
    },
    apply_bleed: {
        label: 'Sangrado Periódico (DoT)',
        icon: '🩸',
        desc: 'Aplica daño periódico en el tiempo según porcentaje del daño del golpe o DPS plano.',
        fields: ['dpsDmgPct', 'dpsFlat', 'durationMs', 'tickIntervalMs']
    },
    bonus_vs_shield: {
        label: 'Daño Extra contra Escudos',
        icon: '💠',
        desc: 'Amplifica el daño del ataque básico contra objetivos que tengan escudo.',
        fields: ['bonusPct']
    },
    execute_bonus: {
        label: 'Ejecución (Daño por Vida Faltante)',
        icon: '💀',
        desc: 'Aumenta el daño del ataque básico contra objetivos debilitados.',
        fields: ['bonusPct']
    },
    echo_strike: {
        label: 'Golpe Eco Adicional',
        icon: '✨',
        desc: 'Dispara un impacto secundario instantáneo sobre el objetivo por un porcentaje del daño.',
        fields: ['echoPct']
    },
    aoe_splash: {
        label: 'Onda Explosiva en Área',
        icon: '💥',
        desc: 'Libera una explosión alrededor del objetivo dañado que afecta enemigos cercanos.',
        fields: ['aoeRadius', 'aoePct']
    }
};

const DEFAULT_BASIC_ATTACK_STYLES = {
    melee_sable: {
        id: 'melee_sable',
        enabled: true,
        category: 'melee',
        name: 'Sable Orbital',
        desc: 'Combo cuerpo a cuerpo de 3 tajos en arco frontal. El 3er golpe barre un arco amplio con daño aumentado y micro-empuje.',
        icon: '⚔️',
        iconPath: 'res://assets/Municiones/Iconos/basicos/Sable Orbital/Sable Orbital.png',
        color: '#ff4d6d',
        damagePct: 105,
        cooldownMs: 480,
        finisherCooldownMs: 750,
        castTimeMs: 100,
        range: 220,
        arcDeg: 120,
        comboLength: 3,
        comboChargeOnMiss: false,
        comboRequiredHits: 2,
        finisherDamagePct: 150,
        finisherArcDeg: 200,
        finisherRangeMult: 1.15,
        finisherPushPx: 45,
        finisherColor: '#ffd166',
        finisherIconPath: '',
        finisherVfxScene: 'res://VFX/scenes/hits/VFX_Hit_blue_wild.tscn',
        comboResetMs: 2400,
        maxTargets: 6,
        allowMoveWhileAttacking: true,
        critBonusPct: 0,
        sound: 'res://Sonido/sfx/Basicos/basico_sable_orbital.ogg',
        soundVolumePercent: 45,
        soundMaxDist: 1000,
        requirements: []
    },
    ranged_kinetic: {
        id: 'ranged_kinetic',
        enabled: true,
        category: 'ranged',
        name: 'Cañón Cinético',
        desc: 'Disparos rápidos a distancia sin frenar la nave. Cada 3er disparo lanza un haz sobrecargado de alto impacto.',
        icon: '🔫',
        iconPath: 'res://assets/Municiones/Iconos/basicos/Canon Cinetico/Canon Cinetico.png',
        color: '#00e5ff',
        damagePct: 90,
        cooldownMs: 400,
        finisherCooldownMs: 700,
        castTimeMs: 100,
        range: 640,
        bulletSpeed: 1400,
        hitRadius: 34,
        comboLength: 3,
        comboChargeOnMiss: false,
        comboRequiredHits: 2,
        finisherDamagePct: 140,
        finisherSpeedMult: 1.25,
        finisherPierce: false,
        pierceCount: 1,
        finisherColor: '#ffd166',
        finisherIconPath: '',
        finisherVfxScene: 'res://VFX/scenes/projectiles/VFX_Hadouken.tscn',
        comboResetMs: 2600,
        allowMoveWhileAttacking: true,
        critBonusPct: 0,
        sound: 'res://Sonido/sfx/Basicos/basico_canon_cinetico.ogg',
        soundVolumePercent: 42,
        soundMaxDist: 1000,
        requirements: []
    },
    special_boomerang: {
        id: 'special_boomerang',
        enabled: true,
        category: 'boomerang',
        name: 'Disco Bumerán',
        desc: 'Lanza un disco giratorio que atraviesa enemigos a la ida y regresa hacia tu nave. Atrapar el disco reduce su cooldown.',
        icon: '🪃',
        iconPath: 'res://assets/Municiones/Iconos/basicos/Disco Bumeran/Disco Bumeran.png',
        color: '#ffd166',
        damagePct: 85,
        returnDamageMult: 1.15,
        cooldownMs: 850,
        finisherCooldownMs: 1100,
        castTimeMs: 100,
        range: 540,
        bulletSpeed: 980,
        returnSpeed: 1180,
        hitRadius: 56,
        catchCdRefundPct: 35,
        maxTargetsPerLeg: 8,
        comboLength: 3,
        comboChargeOnMiss: false,
        comboRequiredHits: 2,
        finisherDamagePct: 115,
        finisherColor: '#ff9f1c',
        finisherIconPath: '',
        finisherVfxScene: 'res://VFX/scenes/projectiles/VFX_Fire_strike.tscn',
        comboResetMs: 3200,
        allowMoveWhileAttacking: true,
        critBonusPct: 0,
        sound: 'res://Sonido/sfx/Basicos/basico_disco_bumeran.ogg',
        soundVolumePercent: 45,
        soundMaxDist: 1100,
        requirements: []
    },
    special_tesla: {
        id: 'special_tesla',
        enabled: true,
        category: 'tesla',
        name: 'Arco Voltaico',
        desc: 'Descarga eléctrica instantánea que impacta en el blanco y rebota entre enemigos cercanos.',
        icon: '⚡',
        iconPath: 'res://assets/Municiones/Iconos/basicos/Arco Voltaico/Arco Voltaico.png',
        color: '#a855f7',
        damagePct: 95,
        cooldownMs: 560,
        finisherCooldownMs: 900,
        castTimeMs: 100,
        range: 460,
        lineWidth: 32,
        bounceCount: 2,
        bounceRadius: 260,
        bounceDmgDecayPct: 15,
        comboLength: 3,
        comboChargeOnMiss: false,
        comboRequiredHits: 2,
        finisherDamagePct: 135,
        finisherExtraBounce: 1,
        finisherColor: '#38bdf8',
        finisherIconPath: '',
        finisherVfxScene: 'res://VFX/scenes/projectiles/VFX_Electric_strike.tscn',
        comboResetMs: 2600,
        allowMoveWhileAttacking: true,
        critBonusPct: 0,
        sound: 'res://Sonido/sfx/Basicos/basico_arco_voltaico.ogg',
        soundVolumePercent: 45,
        soundMaxDist: 1100,
        requirements: []
    }
};

const DEFAULT_BASIC_PASSIVES = {
    ancla_cargas: {
        id: 'ancla_cargas',
        enabled: true,
        name: 'Ancla de Cargas',
        desc: 'Cada impacto básico reinicia el temporizador de todas tus cargas de combo activas sin consumirlas.',
        icon: '⏳',
        color: '#38bdf8',
        trigger: 'on_hit',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'refresh_charge_pools',
        effectParams: { poolId: '*', resetDuration: true, bonusMs: 2500 },
        requirements: []
    },
    dinamo_sobrecarga: {
        id: 'dinamo_sobrecarga',
        enabled: true,
        name: 'Dínamo de Sobrecarga',
        desc: 'Cada 2 impactos básicos genera 1 carga en el pool Sobrecarga Cinética.',
        icon: '⚡',
        color: '#ffd166',
        trigger: 'every_n_hits',
        triggerEveryN: 2,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'generate_charge_pool',
        effectParams: { poolId: 'sobrecarga', stacks: 1 },
        requirements: []
    },
    nucleo_bastion: {
        id: 'nucleo_bastion',
        enabled: true,
        name: 'Núcleo de Bastión',
        desc: 'Cada 2 impactos básicos genera 1 carga defensiva en el pool Bastión de Cargas.',
        icon: '🛡️',
        color: '#4cc9f0',
        trigger: 'every_n_hits',
        triggerEveryN: 2,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'generate_charge_pool',
        effectParams: { poolId: 'bastion', stacks: 1 },
        requirements: []
    },
    pulso_vinculo: {
        id: 'pulso_vinculo',
        enabled: true,
        name: 'Pulso de Vínculo',
        desc: 'Cada 2 impactos básicos genera 1 carga en Vínculo Gravitacional (CC).',
        icon: '🌱',
        color: '#52b788',
        trigger: 'every_n_hits',
        triggerEveryN: 2,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'generate_charge_pool',
        effectParams: { poolId: 'raiz_tactica', stacks: 1 },
        requirements: []
    },
    savia_sintetica: {
        id: 'savia_sintetica',
        enabled: true,
        name: 'Savia Sintética',
        desc: 'Cada 2 impactos básicos genera 1 carga en Síntesis Vital.',
        icon: '💚',
        color: '#80ed99',
        trigger: 'every_n_hits',
        triggerEveryN: 2,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'generate_charge_pool',
        effectParams: { poolId: 'vitalidad', stacks: 1 },
        requirements: []
    },
    sincronizador_orbital: {
        id: 'sincronizador_orbital',
        enabled: true,
        name: 'Sincronizador Orbital',
        desc: 'Cada impacto básico reduce en 350 ms el cooldown restante de tus habilidades de esfera.',
        icon: '🌀',
        color: '#60a5fa',
        trigger: 'on_hit',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 350,
        allowedCategories: [],
        effectType: 'cdr_spheres',
        effectParams: { refundMs: 350, includeUltimate: false },
        requirements: []
    },
    recarga_tactica: {
        id: 'recarga_tactica',
        enabled: true,
        name: 'Recarga Táctica',
        desc: 'Cada impacto básico reduce en 250 ms el cooldown restante de tus municiones Q y W.',
        icon: '🔫',
        color: '#22d3ee',
        trigger: 'on_hit',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 300,
        allowedCategories: [],
        effectType: 'cdr_ammo',
        effectParams: { refundMs: 250 },
        requirements: []
    },
    condensador_escudo: {
        id: 'condensador_escudo',
        enabled: true,
        name: 'Condensador de Escudo',
        desc: 'Cada 3 impactos básicos restaura un 4% de tu escudo máximo.',
        icon: '💠',
        color: '#38bdf8',
        trigger: 'every_n_hits',
        triggerEveryN: 3,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'shield_restore',
        effectParams: { pct: 4, flat: 20 },
        requirements: []
    },
    sifon_casco: {
        id: 'sifon_casco',
        enabled: true,
        name: 'Sifón de Casco',
        desc: 'Cada 3 impactos básicos te cura vida equivalente al 25% del daño infligido.',
        icon: '🩸',
        color: '#f43f5e',
        trigger: 'every_n_hits',
        triggerEveryN: 3,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'hp_heal',
        effectParams: { dmgPct: 25, maxHpPct: 0, flat: 0 },
        requirements: []
    },
    propulsores_kiteo: {
        id: 'propulsores_kiteo',
        enabled: true,
        name: 'Propulsores de Kiting',
        desc: 'Al impactar en movimiento ganás +6% de velocidad durante 3 s (hasta 4 cargas).',
        icon: '💨',
        color: '#34d399',
        trigger: 'while_moving',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 250,
        allowedCategories: [],
        effectType: 'speed_buff',
        effectParams: { speedPct: 6, durationMs: 3000, maxStacks: 4 },
        requirements: []
    },
    frenesi_combate: {
        id: 'frenesi_combate',
        enabled: true,
        name: 'Frenesí de Combate',
        desc: 'Cada impacto aumenta un 8% la cadencia del ataque básico durante 3.5 s (hasta 5 cargas).',
        icon: '🔥',
        color: '#fb923c',
        trigger: 'on_hit',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'attack_speed_ramp',
        effectParams: { fireRatePct: 8, durationMs: 3500, maxStacks: 5 },
        requirements: []
    },
    rompe_escudos: {
        id: 'rompe_escudos',
        enabled: true,
        name: 'Lanza Perfora-Escudos',
        desc: 'Tus ataques básicos infligen +35% de daño adicional contra objetivos con escudo activo.',
        icon: '🔱',
        color: '#818cf8',
        trigger: 'target_shielded',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'bonus_vs_shield',
        effectParams: { bonusPct: 35 },
        requirements: []
    },
    cazador_presas: {
        id: 'cazador_presas',
        enabled: true,
        name: 'Cazador de Presas',
        desc: 'Inflige +40% de daño adicional a enemigos por debajo del 35% de vida.',
        icon: '💀',
        color: '#ef4444',
        trigger: 'target_low_hp',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'execute_bonus',
        effectParams: { bonusPct: 40 },
        requirements: []
    },
    fisura_reactiva: {
        id: 'fisura_reactiva',
        enabled: true,
        name: 'Fisura Reactiva',
        desc: 'El remate del combo aplica +15% de Vulnerabilidad durante 3.5 s para potenciar tus skills.',
        icon: '💔',
        color: '#f472b6',
        trigger: 'on_finisher',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 1200,
        allowedCategories: [],
        effectType: 'apply_vulnerable',
        effectParams: { vulnPct: 15, durationMs: 3500 },
        requirements: []
    },
    filo_hemorragico: {
        id: 'filo_hemorragico',
        enabled: true,
        name: 'Filo Hemorrágico',
        desc: 'El remate del combo aplica sangrado periódico durante 3 s.',
        icon: '🩸',
        color: '#dc2626',
        trigger: 'on_finisher',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 800,
        allowedCategories: [],
        effectType: 'apply_bleed',
        effectParams: { dpsDmgPct: 35, dpsFlat: 15, durationMs: 3000, tickIntervalMs: 1000 },
        requirements: []
    },
    eco_cuantico: {
        id: 'eco_cuantico',
        enabled: true,
        name: 'Eco Cuántico',
        desc: 'Cada 3 impactos básicos dispara un golpe eco adicional por el 45% del daño.',
        icon: '✨',
        color: '#c084fc',
        trigger: 'every_n_hits',
        triggerEveryN: 3,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'echo_strike',
        effectParams: { echoPct: 45 },
        requirements: []
    },
    sobrecarga_area: {
        id: 'sobrecarga_area',
        enabled: true,
        name: 'Onda Expansiva',
        desc: 'El remate del combo detona una onda en 170 px dañando a enemigos cercanos.',
        icon: '💥',
        color: '#f59e0b',
        trigger: 'on_finisher',
        triggerEveryN: 1,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 400,
        allowedCategories: [],
        effectType: 'aoe_splash',
        effectParams: { aoeRadius: 170, aoePct: 55 },
        requirements: []
    }
};

function cloneObj(val) {
    return JSON.parse(JSON.stringify(val));
}

function getBasicAttacksConfig(serverConfig) {
    const raw = (serverConfig && serverConfig.basicAttacksConfig && typeof serverConfig.basicAttacksConfig === 'object')
        ? serverConfig.basicAttacksConfig
        : {};

    const styles = {};
    const rawStyles = (raw.styles && typeof raw.styles === 'object') ? raw.styles : {};
    for (const [id, def] of Object.entries(DEFAULT_BASIC_ATTACK_STYLES)) {
        styles[id] = { ...cloneObj(def), ...(rawStyles[id] ? cloneObj(rawStyles[id]) : {}), id };
    }
    // Conservar estilos personalizados adicionales creados desde AdminDash
    for (const [id, custom] of Object.entries(rawStyles)) {
        if (!styles[id] && custom && typeof custom === 'object') {
            styles[id] = { ...cloneObj(custom), id };
        }
    }

    const passives = {};
    const hasRawPassivesObj = !!(raw.passives && typeof raw.passives === 'object' && !Array.isArray(raw.passives));
    if (hasRawPassivesObj) {
        for (const [id, pCfg] of Object.entries(raw.passives)) {
            if (!pCfg || typeof pCfg !== 'object') continue;
            const baseDef = DEFAULT_BASIC_PASSIVES[id] || {};
            passives[id] = {
                ...cloneObj(baseDef),
                ...cloneObj(pCfg),
                id,
                effectParams: {
                    ...(baseDef.effectParams ? cloneObj(baseDef.effectParams) : {}),
                    ...(pCfg.effectParams && typeof pCfg.effectParams === 'object' ? cloneObj(pCfg.effectParams) : {})
                }
            };
        }
    } else {
        for (const [id, def] of Object.entries(DEFAULT_BASIC_PASSIVES)) {
            passives[id] = cloneObj(def);
        }
    }

    const defaultStyleId = (raw.defaultStyleId && styles[raw.defaultStyleId]) ? raw.defaultStyleId : 'melee_sable';
    const defaultPassiveId = (raw.defaultPassiveId && passives[raw.defaultPassiveId]) ? raw.defaultPassiveId : '';
    const combatLockMs = raw.combatLockMs !== undefined ? Math.max(0, Number(raw.combatLockMs) || 0) : 10000;

    return {
        defaultStyleId,
        defaultPassiveId,
        combatLockMs,
        triggersLib: cloneObj(BASIC_PASSIVE_TRIGGERS),
        effectsLib: cloneObj(BASIC_PASSIVE_EFFECTS_LIB),
        styles,
        passives
    };
}

function sanitizeBasicAttackSelection(rawSel, serverConfig) {
    const cfg = getBasicAttacksConfig(serverConfig);
    const sel = (rawSel && typeof rawSel === 'object') ? rawSel : {};
    let styleId = typeof sel.styleId === 'string' ? sel.styleId.trim() : '';
    if (!styleId || !cfg.styles[styleId] || cfg.styles[styleId].enabled === false) {
        styleId = cfg.defaultStyleId;
    }
    let passiveId = typeof sel.passiveId === 'string' ? sel.passiveId.trim() : '';
    if (passiveId && (!cfg.passives[passiveId] || cfg.passives[passiveId].enabled === false)) {
        passiveId = '';
    }
    const modifierId = typeof sel.modifierId === 'string' ? sel.modifierId.trim() : '';
    return { styleId, passiveId, modifierId };
}

module.exports = {
    BASIC_PASSIVE_TRIGGERS,
    BASIC_PASSIVE_EFFECTS_LIB,
    DEFAULT_BASIC_ATTACK_STYLES,
    DEFAULT_BASIC_PASSIVES,
    getBasicAttacksConfig,
    sanitizeBasicAttackSelection
};
