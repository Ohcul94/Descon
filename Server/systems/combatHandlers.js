const User = require('../models/User');
const Logger = require('../utils/logger');
const { handleEnemyDeath, isEnemyInCombat, wakeEnemy } = require('./enemyLogic');
const { calculateFinalStats, applyHealTalentBonus } = require('./statCalculator');
const { resolveShipModel } = require('../utils/shipUtils');
const { isSafeZone, isSameZone } = require('../utils/zoneUtils');
const { checkAndProcessDeathDrop } = require('./deathDropHelper');
const { computeSplitDamage, recordPlayerDamageHit, emitDeathRecap } = require('./deathRecap');
const SkillManager = require('./skills/SkillManager');
const altarDefenseManager = require('./altarDefenseManager');
const StealthSkill = require('./skills/StealthSkill');
const BlinkSkill = require('./skills/BlinkSkill');
const FrostTrailSkill = require('./skills/FrostTrailSkill');
const SmokeBombSkill = require('./skills/SmokeBombSkill');
const InvulnerabilitySkill = require('./skills/InvulnerabilitySkill');
const HealSkill = require('./skills/HealSkill');
const DamageSkill = require('./skills/DamageSkill');
const BuffSkill = require('./skills/BuffSkill');
const AlphaRegenSkill = require('./skills/AlphaRegenSkill');
const VitalLinkSkill = require('./skills/VitalLinkSkill');
const WindBarrierSkill = require('./skills/WindBarrierSkill');
const HealBeaconSkill = require('./skills/HealBeaconSkill');
const ProvocacionSkill = require('./skills/ProvocacionSkill');
const ResurreccionSkill = require('./skills/ResurreccionSkill');
const FearSphereSkill = require('./skills/FearSphereSkill');
const HookshotSkill = require('./skills/HookshotSkill');
const SkillStrangeDimension = require('./skills/SkillStrangeDimension');
const UltimateSkill = require('./skills/UltimateSkill');
const combatTracker = require('./combatTracker');
const comboSystem = require('./comboSystem');
const { checkRequirements, getSkillMasterConfig } = require('./equipRequirements'); // v400.0: Requisitos de equipamiento (munición y skills)
const { getPlayerRAMAdapter } = require('../utils/ramAdapter');
const { sendInventoryData } = require('./inventoryHandlers');
const visibilityGuard = require('./visibilityGuard'); // v620.0: Ojito de visibilidad de ítems
const { areInSamePartyBySocket, isFriendlyFireEnabled, recordPlayerCombat } = require('../utils/partyUtils'); // v650.0: Bloqueo fuego amigo en party
const { applyDebuff } = require('../utils/debuffUtils');
const { getBasicAttacksConfig, sanitizeBasicAttackSelection } = require('./basicAttackConfig');
const { getBasicCastTimeMs } = require('./basicAttackHandler');

/**
 * Aplica los efectos de impacto declarativos de una munición a un enemigo (PvE).
 * Retorna { finalDamage } tras procesar curaciones o mecánicas.
 */
function applyAmmoImpactMechanicsToEnemy(enemy, ammoConfig, p, io, initialDamage, state) {
    if (!enemy || !ammoConfig || initialDamage <= 0) return { finalDamage: initialDamage };
    const mechanics = Array.isArray(ammoConfig.mechanics) ? [...ammoConfig.mechanics] : [];
    
    // Retrocompatibilidad para municiones con campos planos
    if (ammoConfig.silenceDurationMs && !mechanics.some(m => m.type === 'silence')) {
        mechanics.push({ type: 'silence', duration: ammoConfig.silenceDurationMs });
    }
    if ((ammoConfig.slowDurationMs || ammoConfig.slowAmount) && !mechanics.some(m => m.type === 'slow')) {
        mechanics.push({ type: 'slow', duration: ammoConfig.slowDurationMs || 1000, amount: ammoConfig.slowAmount !== undefined ? ammoConfig.slowAmount : 50 });
    }
    if (ammoConfig.healPctPvE !== undefined && !mechanics.some(m => m.type === 'heal')) {
        mechanics.push({ type: 'heal', healPctPvE: ammoConfig.healPctPvE });
    }
    if (ammoConfig.siphonPct !== undefined && !mechanics.some(m => m.type === 'siphon')) {
        mechanics.push({ type: 'siphon', siphonPct: ammoConfig.siphonPct });
    }
    if (ammoConfig.speedBuffPct !== undefined && !mechanics.some(m => m.type === 'speed_buff')) {
        mechanics.push({ type: 'speed_buff', speedBuffPct: ammoConfig.speedBuffPct, speedBuffDurationMs: ammoConfig.speedBuffDurationMs, speedBuffMaxStacks: ammoConfig.speedBuffMaxStacks });
    }

    const now = Date.now();
    let currentDamage = initialDamage;

    // Si tiene curación pura (heal), el atacante se cura en PvE y no le causa daño al enemigo
    const healMech = mechanics.find(m => m.type === 'heal');
    if (healMech) {
        const healPct = (healMech.healPctPvE !== undefined ? healMech.healPctPvE : 40) / 100;
        const healAmount = applyHealTalentBonus(p, currentDamage * healPct);

        const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
        const mapCfg = maps[p.zone] || maps[p.zone.toString()];
        const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
        let finalHealAmount = healAmount;
        if (healPenaltyMech) {
            if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                finalHealAmount = finalHealAmount * (1 - pct / 100);
            }
            if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                finalHealAmount = Math.max(0, finalHealAmount - fixed);
            }
        }

        const oldHp = p.hp;
        const oldShield = p.shield;
        p.hp = Math.min(p.maxHp, p.hp + finalHealAmount);
        p.shield = Math.min(p.maxShield, p.shield + finalHealAmount);
        const actualHeal = Math.ceil((p.hp - oldHp) + (p.shield - oldShield));
        
        io.to(`zone_${p.zone}`).emit('playerStatSync', { 
            id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield), 
            maxHp: p.maxHp, maxShield: p.maxShield, isDead: p.isDead,
            isInvulnerable: p.isInvulnerable, isInvisible: p.isInvisible,
            healPopup: actualHeal
        });
        combatTracker.trackHealingDone(p.socketId, p.socketId, actualHeal, 'ammo_heal', state);
        currentDamage = 0; // No le hace daño al enemigo

        // v904.0: Registrar curación para mecánicas de totems (healer trial)
        if (!state.pendingHeals) state.pendingHeals = [];
        state.pendingHeals.push({ socketId: p.socketId, amount: actualHeal, x: p.x, y: p.y, zone: p.zone, time: now, source: 'ammo' });

        if (p._ultHealSpeedBuffPct > 0) {
            p.electronSpeedBuffActive = true;
            p.electronSpeedBuffPct = Math.max(p.electronSpeedBuffPct || 0, p._ultHealSpeedBuffPct);
            p.electronSpeedBuffStacks = 1;
            p.electronSpeedBuffEndTime = now + 2500;
            calculateFinalStats(p, state.SERVER_CONFIG);
            io.to(p.socketId).emit('playerStatSync', {
                id: p.socketId,
                electronSpeedBuff: { duration: 2500, pct: p.electronSpeedBuffPct, stacks: 1 }
            });
        }
    }

    // Siphon (Robo de vida al hacer daño)
    const siphonMech = mechanics.find(m => m.type === 'siphon');
    if (siphonMech && currentDamage > 0) {
        const siphonPct = (siphonMech.siphonPct !== undefined ? siphonMech.siphonPct : 25) / 100;
        const siphonAmount = applyHealTalentBonus(p, currentDamage * siphonPct);
        const oldHp = p.hp;
        const oldShield = p.shield;
        p.hp = Math.min(p.maxHp, p.hp + siphonAmount);
        p.shield = Math.min(p.maxShield, p.shield + siphonAmount);
        const actualHeal = Math.ceil((p.hp - oldHp) + (p.shield - oldShield));
        
        io.to(`zone_${p.zone}`).emit('playerStatSync', { 
            id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield), 
            maxHp: p.maxHp, maxShield: p.maxShield, isDead: p.isDead,
            isInvulnerable: p.isInvulnerable, isInvisible: p.isInvisible,
            healPopup: actualHeal
        });
        combatTracker.trackHealingDone(p.socketId, p.socketId, actualHeal, 'ammo_siphon', state);
        if (!state.pendingHeals) state.pendingHeals = [];
        state.pendingHeals.push({ socketId: p.socketId, amount: actualHeal, x: p.x, y: p.y, zone: p.zone, time: now, source: 'ammo' });
    }

    // Speed Buff (Aumento de velocidad de movimiento acumulable)
    const speedMech = mechanics.find(m => m.type === 'speed_buff');
    if (speedMech) {
        const buffPct = speedMech.speedBuffPct !== undefined ? speedMech.speedBuffPct : 15;
        const buffDuration = speedMech.speedBuffDurationMs !== undefined ? speedMech.speedBuffDurationMs : 3000;
        const maxStacks = speedMech.speedBuffMaxStacks !== undefined ? speedMech.speedBuffMaxStacks : 4;
        
        p.electronSpeedBuffActive = true;
        p.electronSpeedBuffPct = buffPct;
        p.electronSpeedBuffDurationMs = buffDuration;
        p.electronSpeedBuffMaxStacks = maxStacks;
        
        if (p.electronSpeedBuffEndTime && p.electronSpeedBuffEndTime > now) {
            p.electronSpeedBuffStacks = Math.min((p.electronSpeedBuffStacks || 0) + 1, maxStacks);
        } else {
            p.electronSpeedBuffStacks = 1;
        }
        p.electronSpeedBuffEndTime = now + buffDuration;
        
        calculateFinalStats(p, state.SERVER_CONFIG);
        io.to(`zone_${p.zone}`).emit('playerStatSync', {
            id: p.socketId,
            speed: p.speed,
            electronSpeedBuff: {
                duration: buffDuration,
                pct: buffPct,
                stacks: p.electronSpeedBuffStacks
            }
        });
    }

    // Debuffs al enemigo (slow, silence, stun, bleed, poison)
    for (const mech of mechanics) {
        if (!mech || !mech.type) continue;
        switch (mech.type) {
            case 'slow': {
                const duration = Number(mech.duration) || 1000;
                const amount = Number(mech.amount) || Number(mech.slowAmount) || 50;
                enemy.isSlowed = true;
                enemy.slowEndTime = Math.max(enemy.slowEndTime || 0, now + duration);
                enemy.slowAmount = Math.max(enemy.slowAmount || 0, amount);
                enemy.slowMultiplier = Math.min(enemy.slowMultiplier || 1.0, Math.max(0.1, 1 - (Math.min(90, enemy.slowAmount) / 100)));
                enemy.lastSlowTime = now;
                break;
            }
            case 'silence': {
                const duration = Number(mech.duration) || 3000;
                enemy.isSilenced = true;
                enemy.silencedUntil = Math.max(enemy.silencedUntil || 0, now + duration);
                enemy.lastSilenceTime = now;
                break;
            }
            case 'stun': {
                const chance = mech.chance !== undefined ? Number(mech.chance) : 100;
                if (Math.random() * 100 <= chance) {
                    const duration = Number(mech.duration) || 1000;
                    enemy.isStunned = true;
                    enemy.stunEndTime = Math.max(enemy.stunEndTime || 0, now + duration);
                    enemy.lastStunTime = now;
                }
                break;
            }
            case 'bleed': {
                const duration = Number(mech.duration) || 3000;
                const dps = Number(mech.damagePerSecond) || 10;
                enemy.isBleeding = true;
                enemy.bleedEndTime = Math.max(enemy.bleedEndTime || 0, now + duration);
                enemy.bleedDps = dps;
                enemy.bleedInterval = 1000;
                enemy.lastBleedTick = now;
                break;
            }
            case 'poison': {
                const duration = Number(mech.duration) || 3000;
                const dps = Number(mech.damagePerSecond) || 10;
                enemy.isPoisoned = true;
                enemy.poisonEndTime = Math.max(enemy.poisonEndTime || 0, now + duration);
                enemy.poisonDps = dps;
                enemy.poisonInterval = 1000;
                enemy.lastPoisonTick = now;
                break;
            }
        }
    }

    return { finalDamage: currentDamage };
}

/**
 * Aplica los efectos de impacto declarativos de una munición a otro jugador (PvP).
 * Retorna { finalDamage } tras procesar curaciones a aliados o mecánicas.
 */
function applyAmmoImpactMechanicsToPlayer(victim, ammoConfig, attacker, io, initialDamage, state) {
    if (!victim || !ammoConfig || victim.isDead) return { finalDamage: initialDamage };
    const mechanics = Array.isArray(ammoConfig.mechanics) ? [...ammoConfig.mechanics] : [];
    
    // Retrocompatibilidad para municiones con campos planos
    if (ammoConfig.silenceDurationMs && !mechanics.some(m => m.type === 'silence')) {
        mechanics.push({ type: 'silence', duration: ammoConfig.silenceDurationMs });
    }
    if ((ammoConfig.slowDurationMs || ammoConfig.slowAmount) && !mechanics.some(m => m.type === 'slow')) {
        mechanics.push({ type: 'slow', duration: ammoConfig.slowDurationMs || 1000, amount: ammoConfig.slowAmount !== undefined ? ammoConfig.slowAmount : 50 });
    }
    if (ammoConfig.healPctVictimPvP !== undefined && !mechanics.some(m => m.type === 'heal')) {
        mechanics.push({ type: 'heal', healPctVictimPvP: ammoConfig.healPctVictimPvP, healPctAttackerPvP: ammoConfig.healPctAttackerPvP });
    }
    if (ammoConfig.siphonPct !== undefined && !mechanics.some(m => m.type === 'siphon')) {
        mechanics.push({ type: 'siphon', siphonPct: ammoConfig.siphonPct });
    }
    if (ammoConfig.speedBuffPct !== undefined && !mechanics.some(m => m.type === 'speed_buff')) {
        mechanics.push({ type: 'speed_buff', speedBuffPct: ammoConfig.speedBuffPct, speedBuffDurationMs: ammoConfig.speedBuffDurationMs, speedBuffMaxStacks: ammoConfig.speedBuffMaxStacks });
    }

    const now = Date.now();
    let currentDamage = initialDamage;

    // Cura en PvP (Soporte/Aliado)
    const healMech = mechanics.find(m => m.type === 'heal');
    if (healMech) {
        const healVictimPct = (healMech.healPctVictimPvP !== undefined ? healMech.healPctVictimPvP : 80) / 100;
        const healAttackerPct = (healMech.healPctAttackerPvP !== undefined ? healMech.healPctAttackerPvP : 30) / 100;
        const healVictim = currentDamage * healVictimPct;
        const healAttacker = applyHealTalentBonus(attacker, currentDamage * healAttackerPct);

        const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
        
        // Penalización víctima
        const victimMapCfg = maps[victim.zone] || maps[victim.zone.toString()];
        const victimHealPenaltyMech = (victimMapCfg && Array.isArray(victimMapCfg.ambience)) ? victimMapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
        let finalHealVictim = healVictim;
        if (victimHealPenaltyMech) {
            if (victimHealPenaltyMech.penaltyPercentage !== undefined && victimHealPenaltyMech.penaltyPercentage !== "") {
                const pct = parseFloat(victimHealPenaltyMech.penaltyPercentage) || 0;
                finalHealVictim = finalHealVictim * (1 - pct / 100);
            }
            if (victimHealPenaltyMech.penaltyFixed !== undefined && victimHealPenaltyMech.penaltyFixed !== "") {
                const fixed = parseFloat(victimHealPenaltyMech.penaltyFixed) || 0;
                finalHealVictim = Math.max(0, finalHealVictim - fixed);
            }
        }

        // Penalización atacante
        const attackerMapCfg = maps[attacker.zone] || maps[attacker.zone.toString()];
        const attackerHealPenaltyMech = (attackerMapCfg && Array.isArray(attackerMapCfg.ambience)) ? attackerMapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
        let finalHealAttacker = healAttacker;
        if (attackerHealPenaltyMech) {
            if (attackerHealPenaltyMech.penaltyPercentage !== undefined && attackerHealPenaltyMech.penaltyPercentage !== "") {
                const pct = parseFloat(attackerHealPenaltyMech.penaltyPercentage) || 0;
                finalHealAttacker = finalHealAttacker * (1 - pct / 100);
            }
            if (attackerHealPenaltyMech.penaltyFixed !== undefined && attackerHealPenaltyMech.penaltyFixed !== "") {
                const fixed = parseFloat(attackerHealPenaltyMech.penaltyFixed) || 0;
                finalHealAttacker = Math.max(0, finalHealAttacker - fixed);
            }
        }
        
        victim.hp = Math.min(victim.maxHp, victim.hp + finalHealVictim);
        victim.shield = Math.min(victim.maxShield, victim.shield + finalHealVictim);
        attacker.hp = Math.min(attacker.maxHp, attacker.hp + finalHealAttacker);
        attacker.shield = Math.min(attacker.maxShield, attacker.shield + finalHealAttacker);
        
        combatTracker.trackHealingDone(attacker.socketId, victim.socketId, Math.round(finalHealVictim), 'pvp_heal_ammo', state);
        combatTracker.trackHealingDone(attacker.socketId, attacker.socketId, Math.round(finalHealAttacker), 'pvp_heal_ammo', state);
        
        io.to(`zone_${attacker.zone}`).emit('playerStatSync', { 
            id: attacker.socketId, hp: Math.ceil(attacker.hp), shield: Math.ceil(attacker.shield), 
            maxHp: attacker.maxHp, maxShield: attacker.maxShield, isDead: attacker.isDead,
            isInvisible: attacker.isInvisible, isInvulnerable: !!attacker.isInvulnerable
        });
        if (attacker._ultHealSpeedBuffPct > 0) {
            victim.electronSpeedBuffActive = true;
            victim.electronSpeedBuffPct = Math.max(victim.electronSpeedBuffPct || 0, attacker._ultHealSpeedBuffPct);
            victim.electronSpeedBuffStacks = 1;
            victim.electronSpeedBuffEndTime = now + 2500;
            calculateFinalStats(victim, state.SERVER_CONFIG);
            io.to(victim.socketId).emit('playerStatSync', {
                id: victim.socketId,
                electronSpeedBuff: { duration: 2500, pct: victim.electronSpeedBuffPct, stacks: 1 }
            });
        }
        currentDamage = 0; // No le causa daño a la víctima
    }

    // Siphon en PvP (Roba vida al dañar a otro jugador)
    const siphonMech = mechanics.find(m => m.type === 'siphon');
    if (siphonMech && currentDamage > 0) {
        const siphonPct = (siphonMech.siphonPct !== undefined ? siphonMech.siphonPct : 25) / 100;
        const siphonAmount = currentDamage * siphonPct;
        attacker.hp = Math.min(attacker.maxHp, attacker.hp + siphonAmount);
        attacker.shield = Math.min(attacker.maxShield, attacker.shield + siphonAmount);
        combatTracker.trackHealingDone(attacker.socketId, attacker.socketId, Math.round(siphonAmount), 'pvp_siphon', state);
        
        io.to(`zone_${attacker.zone}`).emit('playerStatSync', { 
            id: attacker.socketId, hp: Math.ceil(attacker.hp), shield: Math.ceil(attacker.shield), 
            maxHp: attacker.maxHp, maxShield: attacker.maxShield, isDead: attacker.isDead,
            isInvisible: attacker.isInvisible, isInvulnerable: !!attacker.isInvulnerable
        });
    }

    // Speed Buff en PvP
    const speedMech = mechanics.find(m => m.type === 'speed_buff');
    if (speedMech) {
        const buffPct = speedMech.speedBuffPct !== undefined ? speedMech.speedBuffPct : 15;
        const buffDuration = speedMech.speedBuffDurationMs !== undefined ? speedMech.speedBuffDurationMs : 3000;
        const maxStacks = speedMech.speedBuffMaxStacks !== undefined ? speedMech.speedBuffMaxStacks : 4;
        
        attacker.electronSpeedBuffActive = true;
        attacker.electronSpeedBuffPct = buffPct;
        attacker.electronSpeedBuffDurationMs = buffDuration;
        attacker.electronSpeedBuffMaxStacks = maxStacks;
        
        if (attacker.electronSpeedBuffEndTime && attacker.electronSpeedBuffEndTime > now) {
            attacker.electronSpeedBuffStacks = Math.min((attacker.electronSpeedBuffStacks || 0) + 1, maxStacks);
        } else {
            attacker.electronSpeedBuffStacks = 1;
        }
        attacker.electronSpeedBuffEndTime = now + buffDuration;
        
        calculateFinalStats(attacker, state.SERVER_CONFIG);
        io.to(attacker.socketId).emit('playerStatSync', {
            id: attacker.socketId,
            speed: attacker.speed,
            electronSpeedBuff: {
                duration: buffDuration,
                pct: buffPct,
                stacks: attacker.electronSpeedBuffStacks
            }
        });
    }

    // Debuffs a la víctima (slow, silence, stun, bleed, poison)
    for (const mech of mechanics) {
        if (!mech || !mech.type) continue;
        switch (mech.type) {
            case 'slow': {
                const duration = Number(mech.duration) || 1000;
                const amount = Number(mech.amount) || Number(mech.slowAmount) || 200;
                victim.isSlowed = true;
                victim.slowEndTime = Math.max(victim.slowEndTime || 0, now + duration);
                victim.slowPoints = amount;
                victim.slowIsPercentage = false;
                victim.lastSlowTime = now;
                if (io && victim.socketId) {
                    io.to(victim.socketId).emit('slowState', { active: true, amount, isPercentage: false, duration });
                }
                break;
            }
            case 'silence': {
                const duration = Number(mech.duration) || 3000;
                victim.isSilenced = true;
                victim.silencedUntil = Math.max(victim.silencedUntil || 0, now + duration);
                victim.lastSilenceTime = now;
                if (io && victim.socketId) {
                    io.to(victim.socketId).emit('silenceState', { active: true, duration });
                    io.to(victim.socketId).emit('gameNotification', { msg: `🚨 ¡SILENCIADO POR EFECTO DE MUNICIÓN (${duration}ms)! 🚨`, type: "error" });
                }
                break;
            }
            case 'stun': {
                const chance = mech.chance !== undefined ? Number(mech.chance) : 100;
                if (Math.random() * 100 <= chance) {
                    const duration = Number(mech.duration) || 1000;
                    applyDebuff(victim, { type: 'stun', duration }, io, attacker.user || 'Munición');
                }
                break;
            }
            case 'bleed': {
                const duration = Number(mech.duration) || 3000;
                const dps = Number(mech.damagePerSecond) || 10;
                applyDebuff(victim, { type: 'bleed', duration, dps, tickInterval: 1000 }, io, attacker.user || 'Munición');
                break;
            }
            case 'poison': {
                const duration = Number(mech.duration) || 3000;
                const dps = Number(mech.damagePerSecond) || 10;
                applyDebuff(victim, { type: 'poison', duration, dps, tickInterval: 1000 }, io, attacker.user || 'Munición');
                break;
            }
        }
    }

    return { finalDamage: currentDamage };
}

// v301.4: Soporte unificado de habilidades de resurrección


// v247.20: Registro de Habilidades Modulares
SkillManager.registerSkill(new StealthSkill());
SkillManager.registerSkill(new BlinkSkill());
SkillManager.registerSkill(new FrostTrailSkill());
SkillManager.registerSkill(new SmokeBombSkill());
SkillManager.registerSkill(new InvulnerabilitySkill());
SkillManager.registerSkill(new AlphaRegenSkill());
SkillManager.registerSkill(new VitalLinkSkill());
SkillManager.registerSkill(new WindBarrierSkill());
SkillManager.registerSkill(new HealBeaconSkill());
SkillManager.registerSkill(new ProvocacionSkill());
SkillManager.registerSkill(new ResurreccionSkill());
SkillManager.registerSkill(new FearSphereSkill());
SkillManager.registerSkill(new HookshotSkill());
SkillManager.registerSkill(new SkillStrangeDimension());
const ultimateSkillHandler = new UltimateSkill();


// Habilidades de Curación/Soporte
SkillManager.registerSkill(new HealSkill("ESCUDO CELULAR"));
SkillManager.registerSkill(new HealSkill("AUTO-REPARACIÓN"));
SkillManager.registerSkill(new HealSkill("NANO-REGENERACIÓN"));

// Habilidades Ofensivas

// Habilidades de Estado/Buffs
SkillManager.registerSkill(new BuffSkill("REFLECT-OMEGA"));
SkillManager.registerSkill(new BuffSkill("TURBO-IMPULSO"));
SkillManager.registerSkill(new BuffSkill("HYPER-DASH"));

/**
 * registerCombatHandlers
 * Maneja toda la lógica de combate: disparos, habilidades y daño.
 */
function registerCombatHandlers(socket, io, state) {
    
    // Helper para leer dmgMod desde el ítem o master config (shields y engines)
    function readDmgMod(item) {
        const catKey = String(item.id).toLowerCase().startsWith('en') ? 'engines' : 'shields';
        if (state?.SERVER_CONFIG?.shopItems?.[catKey]) {
            const master = state.SERVER_CONFIG.shopItems[catKey].find(sh => String(sh.id) === String(item.id));
            if (master && master.dmgMod !== undefined) {
                return {
                    val: Number(master.dmgMod) || 0,
                    type: master.dmgModType || 'percent'
                };
            }
        }
        if (item.hasOwnProperty('dmgMod') || item.dmgMod !== undefined) {
            return {
                val: Number(item.dmgMod) || 0,
                type: item.dmgModType || 'percent'
            };
        }
        return { val: 0, type: 'percent' };
    }
    
    // SISTEMA DE DAÑO AUTORITATIVO (Anti-Cheat Server-Side)
        // ==== SISTEMA DE CASTEO AUTORITATIVO (Anti-Hack) ====
    function getAmmoCastTimeMs(ammoType, ammoTier, p) {
        try {
            const list = state.SERVER_CONFIG && state.SERVER_CONFIG.shopItems && state.SERVER_CONFIG.shopItems.ammo ? state.SERVER_CONFIG.shopItems.ammo[ammoType] : null;
            const entry = Array.isArray(list) ? (list[ammoTier || 0] || list[0]) : null;
            if (entry) {
                let base = Math.max(0, Number(entry.castTimeMs || 0));
                if (p && p._talentBonuses) {
                    const globalCastRed = Math.abs(Number(p._talentBonuses.cast_time_reduction) || 0);
                    const ammoCastRed = Math.abs(Number(p._talentBonuses[`ammo:${ammoType}:castTimeMs`]) || 0);
                    const mult = Math.max(0.1, 1.0 - (globalCastRed + ammoCastRed));
                    base = Math.round(base * mult);
                }
                if (p && p.ultCastSpeedBuffUntil && p.ultCastSpeedBuffUntil > Date.now()) {
                    base = Math.round(base * 0.6);
                }
                return base;
            }
        } catch(e) {}
        return 0;
    }
    function getSkillCastTimeMs(skillName, p) {
        try {
            let sd = state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData ? state.SERVER_CONFIG.skillsData[skillName] : null;
            if (!sd) {
                const norm = skillName ? skillName.toUpperCase().replace(/Ó/g,"O").replace(/É/g,"E").replace(/Í/g,"I").replace(/Á/g,"A").replace(/Ú/g,"U") : "";
                sd = state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData ? state.SERVER_CONFIG.skillsData[norm] : null;
            }
            if (sd) {
                let base = Math.max(0, Number(sd.castTimeMs || 0));
                if (p && p._talentBonuses) {
                    const globalCastRed = Math.abs(Number(p._talentBonuses.cast_time_reduction) || 0);
                    const skillCastRed = Math.abs(Number(sd.id && p._talentBonuses[`skill:${sd.id}:castTimeMs`]) || 0);
                    const mult = Math.max(0.1, 1.0 - (globalCastRed + skillCastRed));
                    base = Math.round(base * mult);
                }
                if (p && p.ultCastSpeedBuffUntil && p.ultCastSpeedBuffUntil > Date.now()) {
                    base = Math.round(base * 0.6);
                }
                return base;
            }
        } catch(e) {}
        return 0;
    }
    function getSkillEffectiveCooldownMs(skillName, p) {
        try {
            let sd = state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData ? state.SERVER_CONFIG.skillsData[skillName] : null;
            if (!sd) {
                const norm = skillName ? skillName.toUpperCase().replace(/Ó/g,"O").replace(/É/g,"E").replace(/Í/g,"I").replace(/Á/g,"A").replace(/Ú/g,"U") : "";
                sd = state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData ? state.SERVER_CONFIG.skillsData[norm] : null;
            }
            const cd_val = sd ? sd.cd : 10000;
            let cd_ms = (cd_val < 100) ? (cd_val * 1000) : cd_val;
            if (p && p._talentBonuses) {
                const globalCdRed = Math.abs(Number(p._talentBonuses.cooldown_reduction) || 0);
                const skillCdRed = Math.abs(Number(sd?.id && p._talentBonuses[`skill:${sd.id}:cd`]) || 0);
                const mult = Math.max(0.1, 1.0 - (globalCdRed + skillCdRed));
                cd_ms = Math.round(cd_ms * mult);
            }
            return cd_ms;
        } catch(e) {
            return 10000;
        }
    }
    function clearPlayerCast(p) {
        if (p.pendingCast) {
            if (p.pendingCastTimeout) { try{ clearTimeout(p.pendingCastTimeout);}catch(e){} }
            p.pendingCast = null;
            p.pendingCastTimeout = null;
        }
    }
    function validatePendingSkillCast(p, skillName, now, socket) {
        const requiredCastSkill = getSkillCastTimeMs(skillName || '', p);
        if (requiredCastSkill > 0) {
            if (!p.pendingCast || p.pendingCast.type !== 'skill' || (p.pendingCast.skillName || '').toUpperCase() !== (skillName || '').toUpperCase()) {
                if (!p.isAdmin) {
                    socket.emit('castRejected', { reason: 'cast_required', type: 'skill', skillName: skillName, required: requiredCastSkill });
                    socket.emit('gameNotification', { msg: 'CASTEO DE HABILIDAD REQUERIDO: ' + requiredCastSkill + 'ms', type: 'error' });
                    return false;
                }
            } else {
                const elapsedS = now - p.pendingCast.startTime;
                const TOLS = 120;
                if (elapsedS + TOLS < requiredCastSkill && !p.isAdmin) {
                    socket.emit('castRejected', { reason: 'cast_time', type: 'skill', elapsed: elapsedS, required: requiredCastSkill });
                    socket.emit('gameNotification', { msg: 'CASTEO INCOMPLETO: ' + elapsedS + 'ms / ' + requiredCastSkill + 'ms', type: 'error' });
                    return false;
                }
                const distMovedS = Math.hypot(p.x - p.pendingCast.x, p.y - p.pendingCast.y);
                if (distMovedS > 150 && !p.isAdmin) {
                    socket.emit('castRejected', { reason: 'moved_during_cast', type: 'skill' });
                    clearPlayerCast(p);
                    return false;
                }
                clearPlayerCast(p);
            }
        } else {
            if (p.pendingCast && p.pendingCast.type === 'skill') clearPlayerCast(p);
        }
        return true;
    }
    socket.on('playerCastStart', (castData) => {
        const p = state.players[socket.id];
        if (!p || !state.SERVER_CONFIG || p.isDead) return;
        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;
        const isBasicCast = !!(castData && castData.type === 'basic');
        if (!isBasicCast && (p.isSilenced || p.silencedUntil > Date.now())) return;
        if (p.pendingCast) return;
        let required = 0;
        let castType = 'ammo';
        const ammoTypes = ['laser','missile','mine','melee','heal','siphon','emp','electron'];
        let isAmmo = false;
        if (!isBasicCast && (castData.ammoType !== undefined || castData.type === 'ammo' || ammoTypes.includes(castData.ammoType) || ammoTypes.includes(castData.type))) isAmmo = true;
        if (isBasicCast) {
            const baCfg = getBasicAttacksConfig(state.SERVER_CONFIG);
            const sel = sanitizeBasicAttackSelection(p.basicAttack, state.SERVER_CONFIG);
            const styleCfg = baCfg.styles[sel.styleId];
            if (!styleCfg || styleCfg.enabled === false) return;
            required = getBasicCastTimeMs(styleCfg, p);
            if (required <= 0) return;
            const now = Date.now();
            if (p._basicAttackNextAt && now + 100 < p._basicAttackNextAt && !p.isAdmin) {
                socket.emit('castRejected', { reason: 'cooldown', type: 'basic', styleId: styleCfg.id });
                return;
            }
            castType = 'basic';
            p.pendingCast = {
                type: 'basic',
                styleId: styleCfg.id,
                startTime: now,
                duration: required,
                angle: castData.angle || 0,
                x: p.x,
                y: p.y,
                targetId: castData.targetId || null
            };
        } else if (isAmmo) {
            const at = castData.ammoType || castData.type || 'laser';
            const tier = 0;
            const typeKey = ammoTypes.includes(at) ? at : 'laser';
            required = getAmmoCastTimeMs(typeKey, tier, p);
            if (required <= 0) return;
            const now = Date.now();
            if (!p.lastFireTimes) p.lastFireTimes = {};
            const lastFire = p.lastFireTimes[typeKey] || 0;
            let cooldownMs = 120;
            const ammoList = state.SERVER_CONFIG.shopItems && state.SERVER_CONFIG.shopItems.ammo ? state.SERVER_CONFIG.shopItems.ammo[typeKey] : null;
            const ammoMaster = (ammoList && Array.isArray(ammoList)) ? (ammoList[0] || null) : null;
            if (ammoMaster && ammoMaster.cooldown !== undefined) {
                let baseCd = (Number(ammoMaster.cooldown)||120)*0.9;
                if (p && p._talentBonuses) {
                    const ammoCdRed = Math.abs(Number(p._talentBonuses[`ammo:${typeKey}:cooldown`]) || 0);
                    const fireRateBonus = Math.abs(Number(p._talentBonuses.fire_rate_pct) || 0);
                    const mult = Math.max(0.1, 1.0 - (ammoCdRed + fireRateBonus));
                    baseCd = baseCd * mult;
                }
                cooldownMs = Math.max(60, baseCd);
            }
            if (now - lastFire < cooldownMs && !p.isAdmin) {
                socket.emit('castRejected', { reason: 'cooldown', type: 'ammo', ammoType: typeKey });
                return;
            }
            if (!p.ammo || !p.ammo[typeKey] || (p.ammo[typeKey][0]||0) <= 0) {
                socket.emit('castRejected', { reason: 'no_ammo', type: 'ammo' });
                return;
            }
            castType = 'ammo';
            p.pendingCast = {
                type: 'ammo',
                ammoType: typeKey,
                ammoTier: 0,
                startTime: Date.now(),
                duration: required,
                angle: castData.angle || 0,
                x: p.x,
                y: p.y,
                targetId: castData.targetId || null,
                posX: castData.posX,
                posY: castData.posY
            };
        } else {
            const skillName = castData.skillName || castData.name || '';
            if (!skillName) return;
            const sphereIdx = castData.sphereIdx !== undefined ? castData.sphereIdx : (castData.id !== undefined ? castData.id : -1);
            required = getSkillCastTimeMs(skillName, p);
            if (required <= 0) return;
            const now = Date.now();
            if (!p.sphereCooldowns) p.sphereCooldowns = [0,0,0,0];
            const isEquippedUlt = !!(p.equippedUltimate && String(p.equippedUltimate).toUpperCase() === skillName.toUpperCase() && state.SERVER_CONFIG?.skillsData?.[p.equippedUltimate]?.isUltimate);
            const lastUse = isEquippedUlt ? (p.lastUltimateUse || 0) : ((sphereIdx>=0 && sphereIdx<4) ? (p.sphereCooldowns[sphereIdx]||0) : 0);
            const cd_ms = getSkillEffectiveCooldownMs(skillName, p);
            if ((isEquippedUlt || sphereIdx>=0) && now - lastUse < cd_ms && !p.isAdmin) {
                socket.emit('castRejected', { reason: 'cooldown', type: 'skill' });
                return;
            }
            let hasSkill = isEquippedUlt;
            if (!hasSkill && p.spheres && Array.isArray(p.spheres)) {
                hasSkill = p.spheres.some(s => s.equipped && ((s.equipped.skill_name && s.equipped.skill_name.toUpperCase()===skillName.toUpperCase()) || (s.equipped.name && s.equipped.name.toUpperCase()===skillName.toUpperCase())));
            }
            if (!hasSkill && !p.isAdmin) {
                socket.emit('castRejected', { reason: 'no_skill', type: 'skill' });
                return;
            }
            castType = 'skill';
            p.pendingCast = {
                type: 'skill',
                skillName: skillName,
                sphereIdx: sphereIdx,
                startTime: Date.now(),
                duration: required,
                angle: castData.angle || 0,
                x: p.x,
                y: p.y,
                targetId: castData.targetId || null,
                posX: castData.posX,
                posY: castData.posY,
                id: sphereIdx
            };
        }
        if (castType !== 'skill' || String(p.pendingCast.skillName || '').toUpperCase() !== 'STEALTH') {
            StealthSkill.breakStealth(p, io, socket.id);
        }
        const castInfo = {
            id: socket.id,
            type: castType,
            ammoType: p.pendingCast.ammoType,
            ammoTier: p.pendingCast.ammoTier,
            skillName: p.pendingCast.skillName,
            styleId: p.pendingCast.styleId,
            sphereIdx: p.pendingCast.sphereIdx,
            angle: Math.round((p.pendingCast.angle||0)*100)/100,
            x: Math.round(p.x),
            y: Math.round(p.y),
            duration: required,
            targetId: p.pendingCast.targetId
        };
        const isSpecial = typeof p.zone === 'string' && (p.zone.startsWith('arena_') || p.zone.startsWith('extract_') || p.zone.startsWith('dungeon'));
        if (isSpecial) {
            socket.to(`zone_${p.zone}`).emit('playerCastStart', castInfo);
        } else {
            const CELL = 500;
            const fCx = Math.floor(p.x/CELL); const fCy = Math.floor(p.y/CELL);
            const zonePlayers = state.playersByZone[p.zone] || {};
            Object.values(zonePlayers).forEach(other=>{
                if (other.socketId===socket.id) return;
                const oCx = Math.floor(other.x/CELL); const oCy = Math.floor(other.y/CELL);
                if (Math.abs(fCx-oCx)<=3 && Math.abs(fCy-oCy)<=3) io.to(other.socketId).emit('playerCastStart', castInfo);
            });
        }
        p.pendingCastTimeout = setTimeout(()=>{
            if (p.pendingCast && Date.now() - p.pendingCast.startTime >= required + 120) {
                clearPlayerCast(p);
            }
        }, required + 4000);
    });
    socket.on('playerCastCancel', (data) => {
        const p = state.players[socket.id];
        if (!p || !p.pendingCast) return;
        const was = p.pendingCast;
        clearPlayerCast(p);
        const info = { id: socket.id, type: was.type };
        const isSpecial = typeof p.zone === 'string' && (p.zone.startsWith('arena_') || p.zone.startsWith('extract_') || p.zone.startsWith('dungeon'));
        if (isSpecial) {
            socket.to(`zone_${p.zone}`).emit('playerCastCancel', info);
        } else {
            const CELL=500;
            const fCx=Math.floor(p.x/CELL); const fCy=Math.floor(p.y/CELL);
            const zonePlayers=state.playersByZone[p.zone]||{};
            Object.values(zonePlayers).forEach(other=>{
                if(other.socketId===socket.id) return;
                const oCx=Math.floor(other.x/CELL); const oCy=Math.floor(other.y/CELL);
                if(Math.abs(fCx-oCx)<=3 && Math.abs(fCy-oCy)<=3) io.to(other.socketId).emit('playerCastCancel', info);
            });
        }
        socket.emit('castCancelled', { reason: data && data.reason ? data.reason : 'manual' });
    });
socket.on('playerFire', (fireData) => {
        const p = state.players[socket.id];
        if (!p || !state.SERVER_CONFIG) return;

        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        if (p.isSilenced || p.silencedUntil > Date.now()) return;

        // v308: Soporte dinámico para nuevas municiones
        const ammoType = fireData.type || 'laser';
        const ammoTier = 0;
        
        const validTypes = ['laser', 'missile', 'mine', 'melee', 'heal', 'siphon', 'emp', 'electron'];
        const typeKey = validTypes.includes(ammoType) ? ammoType : 'laser';

        // v400.0: Requisitos de equipamiento de munición (nivel, misiones, etc.)
        const ammoList = (state.SERVER_CONFIG.shopItems && state.SERVER_CONFIG.shopItems.ammo) ? state.SERVER_CONFIG.shopItems.ammo[typeKey] : null;
        const ammoMaster = (ammoList && Array.isArray(ammoList)) ? (ammoList[0] || null) : null;

        // v314.0: Rate Limiting de Disparos (Anti-Cheat Cooldown Autoritativo dinámico desde Admin Dash)
        const now = Date.now();
        p.lastFireTimes = p.lastFireTimes || {};
        const lastFire = p.lastFireTimes[typeKey] || 0;
        
        let cooldownMs = 120; // Límite mínimo/fallback entre disparos
        if (ammoMaster && ammoMaster.cooldown !== undefined) {
            // Aplicamos una tolerancia de lag del 10% para no desconectar a jugadores legítimos
            let baseCd = (Number(ammoMaster.cooldown) || 120) * 0.9;
            if (p && p._talentBonuses) {
                const ammoCdRed = Math.abs(Number(p._talentBonuses[`ammo:${typeKey}:cooldown`]) || 0);
                const fireRateBonus = Math.abs(Number(p._talentBonuses.fire_rate_pct) || 0);
                const mult = Math.max(0.1, 1.0 - (ammoCdRed + fireRateBonus));
                baseCd = baseCd * mult;
            }
            cooldownMs = Math.max(60, baseCd);
        }
        
        if (now - lastFire < cooldownMs && !p.isAdmin) {
            return;
        }
        // ==== GATE CASTEO MUNICION (Anti-Hack) ====
        let requiredCastAmmo = getAmmoCastTimeMs(typeKey, 0, p);
        if (requiredCastAmmo > 0) {
            if (!p.pendingCast || p.pendingCast.type !== 'ammo' || p.pendingCast.ammoType !== typeKey) {
                if (!p.isAdmin) {
                    socket.emit('castRejected', { reason: 'cast_required', type: 'ammo', ammoType: typeKey, required: requiredCastAmmo });
                    socket.emit('gameNotification', { msg: 'CASTEO REQUERIDO: ' + requiredCastAmmo + 'ms', type: 'error' });
                    return;
                }
            } else {
                const elapsed = now - p.pendingCast.startTime;
                const TOL = 120;
                if (elapsed + TOL < requiredCastAmmo && !p.isAdmin) {
                    socket.emit('castRejected', { reason: 'cast_time', type: 'ammo', elapsed: elapsed, required: requiredCastAmmo });
                    socket.emit('gameNotification', { msg: 'CASTEO INCOMPLETO: ' + elapsed + 'ms / ' + requiredCastAmmo + 'ms', type: 'error' });
                    return;
                }
                const distMoved = Math.hypot(p.x - p.pendingCast.x, p.y - p.pendingCast.y);
                if (distMoved > 150 && !p.isAdmin) {
                    socket.emit('castRejected', { reason: 'moved_during_cast', type: 'ammo' });
                    clearPlayerCast(p);
                    return;
                }
                clearPlayerCast(p);
            }
        } else {
            if (p.pendingCast && p.pendingCast.type === 'ammo') clearPlayerCast(p);
        }
        p.lastFireTimes[typeKey] = now;
        if (!p.ammo || !p.ammo[typeKey] || (p.ammo[typeKey][0] || 0) <= 0) {
            return; 
        }
        // v620.0: Ojito de visibilidad — munición hidden no puede dispararse ni siquiera con cliente hackeado (excepto admins)
        if (ammoMaster && ammoMaster.hidden && !p.isAdmin) {
            return;
        }
        if (ammoMaster && ammoMaster.requirements && ammoMaster.requirements.length > 0) {
            const reqCheck = checkRequirements(p, ammoMaster.requirements, state.SERVER_CONFIG);
            if (!reqCheck.ok) {
                socket.emit('gameNotification', { msg: `MUNICIÓN BLOQUEADA: ${reqCheck.msg}`, type: 'error' });
                return;
            }
        }

        // Munición como ítem directo permanente (sin decremento por disparo)
        
        // Guardar munición activa en el jugador en el servidor para validar mecánicas en los impactos
        p.selectedAmmo = typeKey;
        p.selectedAmmoTier = 0;

        const shipId = p.currentShipId || 1;
        const model = resolveShipModel(shipId, state.SERVER_CONFIG);
        let baseDamage = (model && model.baseDmg !== undefined) ? Number(model.baseDmg) : 100;

        if (p.equipped && p.equipped.w) {
            p.equipped.w.forEach(item => {
                // v620.0: Ojito de visibilidad — armas hidden no aportan daño (excepto admins)
                const masterItem = (state.SERVER_CONFIG && state.SERVER_CONFIG.shopItems && state.SERVER_CONFIG.shopItems.weapons)
                    ? state.SERVER_CONFIG.shopItems.weapons.find(w => String(w.id) === String(item.id)) : null;
                if (masterItem && masterItem.hidden && !p.isAdmin) return;
                let baseVal = item.base || 0;
                if (!baseVal && masterItem) baseVal = masterItem.base || 0;
                baseDamage += Number(baseVal) || 0;
            });
        }

        // Modificador de daño desde escudos y motores (dmgMod)
        let dmgModFlat = 0;
        let dmgModPct = 0;
        if (p.equipped) {
            ['s', 'e'].forEach(cat => {
                if (Array.isArray(p.equipped[cat])) {
                    p.equipped[cat].forEach(item => {
                        const mod = readDmgMod(item);
                        if (mod.type === 'flat') dmgModFlat += mod.val;
                        else dmgModPct += mod.val;
                    });
                }
            });
        }
        const dmgModMult = 1.0 + (dmgModPct / 100);

        const mults = state.SERVER_CONFIG.ammoMultipliers[typeKey] || [1];
        const multiplier = (mults && mults[0] !== undefined) ? mults[0] : 1;
        const finalAuthorizedDamage = Math.round((baseDamage * multiplier * dmgModMult) + dmgModFlat);

        const rawFireX = Number(fireData.x);
        const rawFireY = Number(fireData.y);
        const useAuthPos = !Number.isFinite(rawFireX) || !Number.isFinite(rawFireY) || Math.hypot(rawFireX - p.x, rawFireY - p.y) > 250;
        const safeFireX = useAuthPos ? Math.round(p.x) : Math.round(rawFireX);
        const safeFireY = useAuthPos ? Math.round(p.y) : Math.round(rawFireY);
        const safeRange = Number.isFinite(Number(fireData.range)) ? Math.max(50, Math.min(2500, Math.round(Number(fireData.range)))) : 600;

        const pData = {
            id: socket.id,
            bulletId: fireData.bulletId,
            damage: Math.round(finalAuthorizedDamage),
            x: safeFireX,
            y: safeFireY,
            angle: Number.isFinite(Number(fireData.angle)) ? Math.round(Number(fireData.angle) * 100) / 100 : 0,
            rotation: Number.isFinite(Number(fireData.rotation)) ? Math.round(Number(fireData.rotation) * 100) / 100 : 0,
            type: ammoType,
            ammoType: 0,
            targetId: fireData.targetId,
            range: safeRange
        };
        if (Number.isFinite(Number(fireData.bulletSpeed))) pData.bulletSpeed = Math.max(50, Math.min(3500, Number(fireData.bulletSpeed)));
        if (Number.isFinite(Number(fireData.explosionRadius))) pData.explosionRadius = Math.max(0, Math.min(600, Number(fireData.explosionRadius)));
        if (Number.isFinite(Number(fireData.lifetimeMs))) pData.lifetimeMs = Math.max(50, Math.min(15000, Number(fireData.lifetimeMs)));
        if (Number.isFinite(Number(fireData.deceleration))) pData.deceleration = Math.max(0, Math.min(5000, Number(fireData.deceleration)));

        recordPlayerCombat(p, state);
        StealthSkill.breakStealth(p, io, socket.id);

        // Consumir al SALIR los detonadores de combos, golpe potenciado y emboscada (si erra el disparo, se pierden)
        comboSystem.onAmmoFired({
            player: p,
            ammoType: typeKey,
            state,
            socket,
            io,
            bulletId: fireData.bulletId,
            lifetimeMs: fireData.lifetimeMs
        });

        // v2.4: AOI adaptativo para playerFire
        // - Zonas especiales (arena_, extract_): broadcast completo para que todos vean los disparos
        // - Zonas normales: filtro por 3 celdas de radio
        const isSpecialZoneFire = typeof p.zone === 'string' && (p.zone.startsWith('arena_') || p.zone.startsWith('extract_') || p.zone.startsWith('dungeon'));
        if (isSpecialZoneFire) {
            socket.to(`zone_${p.zone}`).emit('playerFire', pData);
        } else {
            const FIRE_CELL_SIZE = 500;
            const fCx = Math.floor(p.x / FIRE_CELL_SIZE);
            const fCy = Math.floor(p.y / FIRE_CELL_SIZE);
            const zonePlayers = state.playersByZone[p.zone] || {};
            Object.values(zonePlayers).forEach(other => {
                if (other.socketId === socket.id) return;
                const oCx = Math.floor(other.x / FIRE_CELL_SIZE);
                const oCy = Math.floor(other.y / FIRE_CELL_SIZE);
                if (Math.abs(fCx - oCx) <= 3 && Math.abs(fCy - oCy) <= 3) {
                    io.to(other.socketId).emit('playerFire', pData);
                }
            });
        }


    });

    // SINCRONIZAR SLOTS DE MUNICIÓN EQUIPADOS (Q/W) PARA FILTRAR COMBOS INÚTILES EN HUD
    socket.on('syncAmmoSlots', (data) => {
        const p = state.players[socket.id];
        if (!p || !data || !Array.isArray(data.slots)) return;
        p.clientAmmoSlots = data.slots
            .slice(0, 4)
            .map(s => String(s || '').trim().toLowerCase())
            .filter(typeKey => typeKey && p.ammo && p.ammo[typeKey] && (p.ammo[typeKey][0] || 0) > 0);
        comboSystem.syncComboCharges(p, socket, state, io);
    });

    // SISTEMA DE HABILIDADES DE ESFERAS (Soporte Polimórfico v262.10)
    socket.on('playerSphereSkill', async (data) => {
        if (!data || typeof data !== 'object' || typeof data.skillName !== 'string' || !data.skillName.trim()) return;
        const p = state.players[socket.id];
        if (!p || p.isDead || !state.SERVER_CONFIG) return;

        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        const sphereIdx = (data.id !== undefined) ? data.id : data.sphereIdx;
        if (sphereIdx === undefined || sphereIdx < 0 || sphereIdx > 3) return;

        // SILENCIO: bloquea el lanzamiento de skills de esfera (mismo criterio que
        // playerCastStart/playerFire). Ignora para admins para no romper pruebas.
        if (!p.isAdmin && (p.isSilenced || p.silencedUntil > Date.now())) {
            socket.emit('gameNotification', { msg: '🚫 SILENCIADO: no puedes usar habilidades.', type: 'error' });
            return;
        }

        // v270.0: Blindaje de Habilidad (Verificar que el jugador la posea equipada)
        let hasSkillEquipped = false;
        if (p.spheres && Array.isArray(p.spheres)) {
            hasSkillEquipped = p.spheres.some(s => s.equipped && (
                (s.equipped.skill_name && s.equipped.skill_name.toUpperCase() === data.skillName.toUpperCase()) ||
                (s.equipped.name && s.equipped.name.toUpperCase() === data.skillName.toUpperCase())
            ));
        }

        if (!hasSkillEquipped && !p.isAdmin) {
            Logger.warn('SECURITY', `Uso no autorizado de habilidad: [${p.user}] intentó usar "${data.skillName}" sin tenerla equipada.`);
            return;
        }

        // v760.5: Fail-safe en combate: Verificar que el jugador cumpla los requisitos de la habilidad (ej. esferas requeridas)
        const skillMaster = getSkillMasterConfig(data.skillName, state.SERVER_CONFIG);
        if (skillMaster && skillMaster.config && Array.isArray(skillMaster.config.requirements) && skillMaster.config.requirements.length > 0) {
            const reqCheck = checkRequirements(p, skillMaster.config.requirements, state.SERVER_CONFIG);
            if (!reqCheck.ok) {
                Logger.warn('SECURITY', `Intento de uso de habilidad bloqueada por requisitos: [${p.user}] intentó usar "${data.skillName}": ${reqCheck.msg}`);
                // Desequipar automáticamente de la ranura para subsanar cualquier desincronía
                const user = (socket.dbUser) ? socket.dbUser : getPlayerRAMAdapter(p);
                if (user && user.gameData && Array.isArray(user.gameData.spheres)) {
                    for (let s of user.gameData.spheres) {
                        if (s && s.equipped && (
                            (s.equipped.skill_name && s.equipped.skill_name.toUpperCase() === data.skillName.toUpperCase()) ||
                            (s.equipped.name && s.equipped.name.toUpperCase() === data.skillName.toUpperCase())
                        )) {
                            s.equipped = null;
                        }
                    }
                    user.markModified('gameData.spheres');
                    if (typeof user.save === 'function') await user.save();
                    p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
                    sendInventoryData(socket, user);
                }
                socket.emit('gameNotification', { 
                    msg: `HABILIDAD BLOQUEADA: ${reqCheck.msg}. Ha sido desequipada.`, 
                    type: 'error' 
                });
                return;
            }
        }

        const now = Date.now();
        if (!validatePendingSkillCast(p, data.skillName || '', now, socket)) {
            return;
        }
        if (!p.sphereCooldowns) p.sphereCooldowns = [0, 0, 0, 0];
        const lastUse = p.sphereCooldowns[sphereIdx] || 0;
        
        const cd_ms = getSkillEffectiveCooldownMs(data.skillName, p);
        if (now - lastUse < cd_ms) return;

        // Actualizar cooldown antes de ejecutar para evitar spam
        p.sphereCooldowns[sphereIdx] = now;

        // v247.20: Sistema Modular de Habilidades (Prioridad)
        const handled = SkillManager.useSkill(data.skillName, p, data, { io, state, socket });
        if (handled) {
            recordPlayerCombat(p, state, now);
            if (String(data.skillName || '').toUpperCase() !== 'STEALTH') {
                StealthSkill.breakStealth(p, io, socket.id);
            }
        } else {
            console.warn(`[SKILL] Habilidad no reconocida o no migrada: ${data.skillName}`);
        }
    });

    // USO DE HABILIDAD DEFINITIVA (Slot 3)
    socket.on('playerUseUltimate', (data = {}) => {
        const p = state.players[socket.id];
        if (!p || p.isDead || !state.SERVER_CONFIG) return;

        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;
        if (p.isSilenced || p.silencedUntil > Date.now()) return;

        const ultKey = p.equippedUltimate ? String(p.equippedUltimate) : '';
        const cfg = (ultKey && state.SERVER_CONFIG.skillsData) ? state.SERVER_CONFIG.skillsData[ultKey] : null;
        if (!cfg || !cfg.isUltimate) {
            if (ultKey) {
                const { validatePlayerUltimateRequirements } = require('./equipRequirements');
                validatePlayerUltimateRequirements(p, socket.dbUser, state.SERVER_CONFIG, socket);
                calculateFinalStats(p, state.SERVER_CONFIG);
            } else {
                socket.emit('gameNotification', { msg: 'NO TENÉS NINGUNA DEFINITIVA EQUIPADA.', type: 'warning' });
            }
            return;
        }

        if (Array.isArray(cfg.requirements) && cfg.requirements.length > 0) {
            const reqCheck = checkRequirements(p, cfg.requirements, state.SERVER_CONFIG);
            if (!reqCheck.ok) {
                const { validatePlayerUltimateRequirements } = require('./equipRequirements');
                validatePlayerUltimateRequirements(p, socket.dbUser, state.SERVER_CONFIG, socket);
                calculateFinalStats(p, state.SERVER_CONFIG);
                return;
            }
        }

        const now = Date.now();
        if (!validatePendingSkillCast(p, ultKey, now, socket)) {
            return;
        }
        const cdMs = getSkillEffectiveCooldownMs(ultKey, p);
        if (p.lastUltimateUse && (now - p.lastUltimateUse < cdMs) && !p.isAdmin) {
            return;
        }
        p.lastUltimateUse = now;

        ultimateSkillHandler.execute(p, { ...data, skillName: ultKey }, { io, state, socket });
        recordPlayerCombat(p, state, now);
        StealthSkill.breakStealth(p, io, socket.id);
        socket.emit('ultimateTriggered', { ultName: ultKey, cdMs: cdMs });
    });

    // IMPACTO DE ESFERA DE TERROR (Mecanismo Autoritativo)
    socket.on('fearSphereHit', async (data) => {
        const p = state.players[socket.id];
        if (!p || p.isDead || !state.SERVER_CONFIG || !data || typeof data !== 'object') return;
        
        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        // Autoridad del servidor: exigir lanzamiento activo de ESFERA DE TERROR registrado por FearSphereSkill
        const now = Date.now();
        const activeCast = p._activeFearSphere;
        if (!p.isAdmin) {
            if (!activeCast || now > activeCast.expiresAt) {
                Logger.warn('SECURITY', `fearSphereHit sin casteo activo de [${p.user}]`);
                return;
            }
        }

        const targetId = data.enemyId || data.victimId;
        if (!targetId) return;
        const target = state.enemies[targetId] || state.players[targetId];
        if (!target || target.hp <= 0 || target.isInvulnerable || target.inStrangeDimension) return;
        if (target === p) return;

        // Validar misma zona y distancia autoritativa
        if (!isSameZone(p.zone, target.zone)) return;
        const maxRange = activeCast ? activeCast.maxRange : 1400;
        const dist = Math.hypot((target.x || 0) - (p.x || 0), (target.y || 0) - (p.y || 0));
        if (!p.isAdmin && dist > maxRange) {
            Logger.warn('SECURITY', `fearSphereHit fuera de rango de [${p.user}]: ${Math.round(dist)}px > ${maxRange}px`);
            return;
        }

        // Evitar múltiples impactos sobre el mismo objetivo con un único lanzamiento
        if (activeCast) {
            if (activeCast.hitIds.has(String(targetId))) return;
            if (activeCast.hitIds.size >= 15) return;
            activeCast.hitIds.add(String(targetId));
        }

        // Validación PvP / fuego amigo si el objetivo es otro jugador
        if (target.socketId) {
            const mapCfg = state.SERVER_CONFIG?.mapsConfig?.[String(target.zone)] || state.SERVER_CONFIG?.mapsConfig?.[target.zone] || null;
            const isMandatory = mapCfg && ['mandatory', 'full_drop', 'partial_drop', 'inferno'].includes(mapCfg.pvpMode);
            if (!isMandatory && (!p.pvpEnabled || !target.pvpEnabled)) {
                return;
            }
            const friendlyFire = isFriendlyFireEnabled(mapCfg);
            if (!friendlyFire && areInSamePartyBySocket(socket.id, target.socketId, state)) {
                return;
            }
            const friendlyFireClan = !!(mapCfg && mapCfg.friendlyFireClan);
            if (!friendlyFireClan && p.clanId && target.clanId && String(p.clanId) === String(target.clanId)) {
                return;
            }
        }

        // 1. Aplicar daño AUTORITATIVO desde configuración del servidor (nunca desde data.damage del cliente)
        const fearCfg = state.SERVER_CONFIG?.skillsData?.['ESFERA DE TERROR'] || {};
        let damage = activeCast ? activeCast.damage : (Number(fearCfg.amount) || 500);
        const fearComboRes = comboSystem.onSkillHit({
            attacker: p,
            target,
            isPvP: !!target.socketId,
            skillName: 'ESFERA DE TERROR',
            damage,
            io,
            state,
            attackerSocket: socket
        });
        if (fearComboRes.bonusDamage > 0) {
            damage += fearComboRes.bonusDamage;
        }
        let actualDmg = 0;
        const oldHp = target.hp || 0;
        if (target.shield >= damage) {
            target.shield -= damage;
        } else {
            target.hp -= (damage - target.shield);
            target.shield = 0;
        }
        if (target.hp < 0) target.hp = 0;
        actualDmg = Math.ceil(oldHp - target.hp);

        // 2. Aplicar Fear (Miedo) con duración AUTORITATIVA del servidor
        const durationMs = activeCast ? activeCast.duration : Math.max(250, Math.min(15000, Number(fearCfg.duration) || 3000));
        target.isFeared = true;
        target.fearEndTime = now + durationMs;

        // Si el objetivo es un enemigo o boss, despertarlo y ponerlo en combate aunque el skill no haga daño
        if (!target.socketId) {
            wakeEnemy(target, socket.id, p, state, now, { addPullThreat: true });
            if (damage > 0 && target.threatTable) {
                target.threatTable.addDamageThreat(socket.id, damage, p);
            }
            if (target.hp <= 0) {
                await handleEnemyDeath(targetId, socket.id, state, io);
            }
        }

        if (target.socketId) {
            recordPlayerCombat(p, state, now);
            recordPlayerCombat(target, state, now);
            p.lastPvpCombatTime = now;
            target.lastPvpCombatTime = now;
            if (target.hp <= 0) {
                target.hp = 0;
                target.isDead = true;
                checkAndProcessDeathDrop(target, io, state);
            } else {
                io.to(target.socketId).emit('stunState', { active: true, duration: durationMs, isFear: true });
                io.to(target.socketId).emit('gameNotification', { msg: "😱 ¡ESTÁS BAJO EFECTO DE TERROR! Tus controles se han invertido.", type: "error" });
            }
        }

        // Sincronizar stats del target
        io.to(`zone_${target.zone}`).emit('playerStatSync', {
            id: target.socketId || target.id,
            hp: Math.ceil(target.hp),
            shield: Math.ceil(target.shield),
            isDead: target.hp <= 0,
            isFeared: target.hp > 0
        });

        if (!target.socketId) {
            io.to(`zone_${p.zone}`).emit('enemyDamaged', { id: target.id, hp: Math.max(0, target.hp), shield: target.shield, bulletId: "fear_hit" });
        }
    });

    // IMPACTO EN ENEMIGO
    socket.on('enemyHit', async (data) => {
        if (!data || typeof data !== 'object') return;
        const { enemyId, bulletId, damage } = data;
        const enemy = state.enemies[enemyId];
        const p = state.players[socket.id];
        if (!enemy || !p || !state.SERVER_CONFIG || p.isDead || p.inStrangeDimension) return;
        if (!isSameZone(p.zone, enemy.zone)) return;

        // v314.0: Rate Limiting de Impactos (Anti-Cheat Damager)
        const now = Date.now();
        p.lastHitTimes = p.lastHitTimes || {};
        const lastHit = p.lastHitTimes[enemyId] || 0;
        const minHitCooldown = 120; // 120ms mínimo entre impactos en el mismo objetivo
        if (now - lastHit < minHitCooldown && !p.isAdmin) {
            return;
        }
        p.lastHitTimes[enemyId] = now;

        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        // HOOKSHOT: El proyectil hook impactó al enemigo (requiere casteo activo autorizado)
        if (data.bulletType === "hook") {
            const hookWindow = p._hookshotActive;
            const maxHookRange = Math.max(1000, Number(hookWindow?.range || 1400)) + 250;
            const hookDist = Math.hypot((enemy.x || 0) - (p.x || 0), (enemy.y || 0) - (p.y || 0));
            if (!p.isAdmin) {
                if (!hookWindow || now > hookWindow.expiresAt || !isSameZone(hookWindow.zone, enemy.zone) || hookDist > maxHookRange) {
                    Logger.warn('SECURITY', `Hookshot no autorizado bloqueado para [${p.user}] (dist=${Math.round(hookDist)}px).`);
                    return;
                }
            }
            p._hookshotActive = null;
            let hookDmg = p._hookshotDamage || 0;
            if (hookDmg > 0 && enemy.vulnerabilityUntil && Date.now() < Number(enemy.vulnerabilityUntil)) {
                const hVulnMult = Math.max(1, Number(enemy.vulnerabilityMult) || 1);
                if (hVulnMult > 1) hookDmg = Math.max(hookDmg + 1, Math.round(hookDmg * hVulnMult));
            }
            const hookComboRes = comboSystem.onSkillHit({
                attacker: p,
                target: enemy,
                isPvP: false,
                skillName: 'HOOKSHOT',
                damage: hookDmg,
                io,
                state,
                attackerSocket: socket
            });
            if (hookComboRes.bonusDamage > 0) {
                hookDmg += hookComboRes.bonusDamage;
            }
            const pullSpeed = p._hookshotPullSpeed || 1500;

            if (hookDmg > 0) {
                const oldHp = enemy.hp || 0;
                if (enemy.shield >= hookDmg) {
                    enemy.shield -= hookDmg;
                } else {
                    enemy.hp -= (hookDmg - enemy.shield);
                    enemy.shield = 0;
                }
                if (enemy.hp < 0) enemy.hp = 0;
                const actualDmg = Math.ceil(oldHp - enemy.hp);

                if (enemy.socketId) {
                    io.to(`zone_${enemy.zone}`).emit('playerStatSync', {
                        id: enemy.socketId || enemy.id,
                        hp: Math.ceil(enemy.hp),
                        shield: Math.ceil(enemy.shield),
                        isDead: enemy.hp <= 0
                    });
                }

                if (!enemy.playerDamage) enemy.playerDamage = {};
                enemy.playerDamage[socket.id] = (enemy.playerDamage[socket.id] || 0) + hookDmg;
                combatTracker.trackDamageDealt(socket.id, enemyId, hookDmg, 'pve', state);
                if (enemy.threatTable && hookDmg > 0) {
                    enemy.threatTable.addDamageThreat(socket.id, hookDmg, p);
                }
            }

            // Aggro y combate (incluso con daño 0)
            enemy.lastHit = Date.now();
            enemy.lastHitter = socket.id;
            if (enemy.isAsleep) {
                enemy.isAsleep = false;
                enemy.sleepEndTime = 0;
                enemy.sleepDmgPerSecond = 0;
            }
            recordPlayerCombat(p, state);

            socket.emit('enemyDamaged', { id: enemyId, hp: Math.max(0, enemy.hp), shield: enemy.shield, bulletId: data.bulletId, damage: hookDmg });

            if (enemy.hp <= 0 && !enemy.isDeadProcessed) {
                handleEnemyDeath(enemyId, io, state, socket.id);
            }

            // Arrastre del jugador hacia el enemigo
            if (p._hookPullTimer) {
                clearTimeout(p._hookPullTimer);
                p._hookPullTimer = null;
            }

            const startX = p.x;
            const startY = p.y;
            const angleToEnemy = Math.atan2(enemy.y - p.y, enemy.x - p.x);
            const pullDist = 100;
            const targetX = enemy.x - Math.cos(angleToEnemy) * pullDist;
            const targetY = enemy.y - Math.sin(angleToEnemy) * pullDist;
            const dist = Math.hypot(targetX - startX, targetY - startY);
            const pullDurationMs = Math.min(2000, Math.max(100, (dist / pullSpeed) * 1000));

            const pullId = Date.now() + '_' + Math.random();
            p._activeHookPull = {
                id: pullId,
                startX: startX,
                startY: startY,
                targetX: targetX,
                targetY: targetY,
                speed: pullSpeed,
                startTime: Date.now(),
                duration: pullDurationMs,
                enemyId: enemy.id
            };

            io.to(`zone_${p.zone}`).emit('hookPulled', {
                victimId: socket.id,
                attackerId: enemy.id,
                pullSpeed: pullSpeed,
                targetX: targetX,
                targetY: targetY,
                duration: pullDurationMs
            });

            p._hookPullTimer = setTimeout(() => {
                p._hookPullTimer = null;
                // Si el pull fue cancelado por Blink u otra acción, abortar
                if (!p._activeHookPull || p._activeHookPull.id !== pullId) return;

                p._activeHookPull = null;
                p.x = targetX;
                p.y = targetY;
                p.justBlinked = true;
                p.authorizedTeleport = { x: p.x, y: p.y, zone: p.zone, timestamp: Date.now() };
                p.lastMoveTime = Date.now();

                socket.emit('playerStatSync', {
                    id: socket.id,
                    x: p.x,
                    y: p.y,
                    hp: p.hp,
                    shield: p.shield,
                    maxHp: p.maxHp,
                    maxShield: p.maxShield
                });
            }, pullDurationMs + 50);

            p._hookshotDamage = null;
            p._hookshotPullSpeed = null;
            return;
        }

        const dist = Math.hypot(p.x - enemy.x, p.y - enemy.y);
        if (dist > 1800) return;
        let isBlocked = enemy.isInvulnerable;
        if (enemy.ai && enemy.ai._isDefenseSkillActive) {
            if (enemy.colorState) {
                const requiredColor = enemy.colorState.bossColor;
                const playerColor = p.colorState;
                if (playerColor !== requiredColor) {
                    isBlocked = true;
                    socket.emit('combatLog', `⚠️ La barrera del Boss es ${requiredColor.toUpperCase()}. ¡Tu color actual es ${playerColor ? playerColor.toUpperCase() : "NINGUNO"}!`);
                }
            } else {
                isBlocked = true;
            }
        }

        // Verificar si el Muro de Energía (wall_dome) está activo y el jugador está fuera del área
        let isOutsideDome = false;
        let activeDomeRadius = 300;
        if (enemy.defState) {
            for (const mId in enemy.defState) {
                const s = enemy.defState[mId];
                if (s.isActive && s.type === "wall_dome") {
                    activeDomeRadius = s.radius || 300;
                    if (dist > activeDomeRadius) {
                        isOutsideDome = true;
                        break;
                    }
                }
            }
        }

        if (isBlocked || isOutsideDome) {
            enemy.lastHit = Date.now();
            recordPlayerCombat(p, state);
            if (isOutsideDome) {
                socket.emit('combatLog', `⚠️ El enemigo está protegido por un Muro de Energía. Debes ingresar al área (${Math.round(activeDomeRadius)}px) para hacerle daño.`);
            }
            return;
        }

        const shipId = p.currentShipId || 1;
        const model = resolveShipModel(shipId, state.SERVER_CONFIG);
        let weaponsBase = (model && model.baseDmg !== undefined) ? Number(model.baseDmg) : 100; // Daño base de la nave

        if (p.equipped && p.equipped.w) {
            p.equipped.w.forEach(it => {
                let baseVal = it.base || 0;
                if (!baseVal && state.SERVER_CONFIG && state.SERVER_CONFIG.shopItems && state.SERVER_CONFIG.shopItems.weapons) {
                    const master = state.SERVER_CONFIG.shopItems.weapons.find(w => String(w.id) === String(it.id));
                    if (master) baseVal = master.base || 0;
                }
                weaponsBase += Number(baseVal) || 0;
            });
        }

        // Multiplicador de munición activa
        const mults = state.SERVER_CONFIG.ammoMultipliers?.[p.selectedAmmo || 'laser'] || [1];
        let maxAmmoMult = (mults && mults[0] !== undefined) ? mults[0] : 1;

        // Modificador de daño desde escudos y motores (dmgMod)
        let dmgModFlat = 0;
        let dmgModPct = 0;
        if (p.equipped) {
            ['s', 'e'].forEach(cat => {
                if (Array.isArray(p.equipped[cat])) {
                    p.equipped[cat].forEach(item => {
                        const mod = readDmgMod(item);
                        if (mod.type === 'flat') dmgModFlat += mod.val;
                        else dmgModPct += mod.val;
                    });
                }
            });
        }
        const dmgModMult = 1.0 + (dmgModPct / 100);
        let weaponTalentBonus = 0;
        if (p._talentBonuses && p.equipped && Array.isArray(p.equipped.w)) {
            p.equipped.w.forEach(w => {
                if (w && w.id && p._talentBonuses[`weapon:${w.id}:base`]) {
                    weaponTalentBonus += Number(p._talentBonuses[`weapon:${w.id}:base`]) || 0;
                }
            });
            weaponTalentBonus += Number(p._talentBonuses.weapon_equip_pct) || 0;
        }
        const activeAmmo = (data.bulletType && state.SERVER_CONFIG.shopItems?.ammo?.[data.bulletType])
            ? data.bulletType
            : (p.selectedAmmo || 'laser');
        let ammoTalentBonus = 0;
        if (p._talentBonuses) {
            ammoTalentBonus = Number(p._talentBonuses[`ammo:${activeAmmo}:damage`]) || Number(p._talentBonuses[`ammo:${activeAmmo}:dmg_pct`]) || 0;
        }
        const ultDmgBuff = (p.ultDamageBuffUntil && p.ultDamageBuffUntil > Date.now()) ? ((p.ultDamageBuffPct || 25) / 100) : 0;
        const talentDmgMultBase = 1.0 + (p._talentBonuses?.laser_dmg_pct || 0) + (p._talentBonuses?.dmg_pct || 0) + weaponTalentBonus + ammoTalentBonus;

        // Permitimos un 50% extra para críticos/buffs del cliente (antes del buff autoritativo de Definitiva)
        let maxAllowed = (weaponsBase * maxAmmoMult + dmgModFlat) * dmgModMult * talentDmgMultBase * 1.5;
        if (maxAllowed < 1000) maxAllowed = 1000;
        
        let finalDamage = (damage !== null && damage !== undefined && Number.isFinite(parseFloat(damage)))
            ? parseFloat(damage)
            : 100; // Fallback solo si damage es null/undefined/NaN, no si es 0 (wake-up sin daño)
        const nowHit = Date.now();
        const hasValidReflect = !!(p.reflectActive && p.reflectEndTime && nowHit <= (p.reflectEndTime + 1500));
        const isReflect = !!data.isReflect && (hasValidReflect || p.isAdmin);
        if (data.isReflect && !isReflect) {
            Logger.warn('SECURITY', `Bypass isReflect bloqueado en enemyHit para [${p.user}] (sin REFLECT-OMEGA activo).`);
        }
        const effectiveMaxAllowed = isReflect
            ? Math.max(maxAllowed * 2.5, (Number(enemy.damage) || 500) * Math.max(1, Number(p.reflectMult) || 1) * 3)
            : maxAllowed;
        if (finalDamage > effectiveMaxAllowed && !p.isAdmin) {
            Logger.warn('SECURITY', `Daño PvE excedido de [${p.user}] a enemigo [${enemy.name}]: reportado ${finalDamage}, máx permitido ${Math.round(effectiveMaxAllowed)} (reflect: ${isReflect})`);
            finalDamage = effectiveMaxAllowed;
        }
        if (ultDmgBuff > 0 && finalDamage > 0 && !isReflect) {
            finalDamage = Math.round(finalDamage * (1 + ultDmgBuff));
        }

        if (finalDamage <= 0) {
            wakeEnemy(enemy, socket.id, p, state, Date.now(), { addPullThreat: true });
            socket.emit('enemyDamaged', { id: enemyId, hp: Math.max(0, enemy.hp), shield: enemy.shield, bulletId, damage: 0 });
            return;
        }

        const activeTier = 0;
        const ammoList = state.SERVER_CONFIG.shopItems?.ammo?.[activeAmmo] || state.SERVER_CONFIG.shopItems?.ammo?.[p.selectedAmmo || 'laser'] || [];
        const ammoConfig = ammoList[0] || {};


        // v903.0: El Juicio del Coloso - ventana de vulnerabilidad del jefe.
        // Se aplica DESPUÉS de la validación anti-cheat porque el bonus lo otorga el servidor.
        let isEnemyVulnerable = false;
        let activeVulnMult = 1;
        if (enemy.vulnerabilityUntil && Date.now() < Number(enemy.vulnerabilityUntil)) {
            activeVulnMult = Math.max(1, Number(enemy.vulnerabilityMult) || 1);
            if (activeVulnMult > 1) {
                isEnemyVulnerable = true;
                finalDamage = Math.max(finalDamage + 1, Math.round(finalDamage * activeVulnMult));
            }
        }

        if (isReflect) {
            // Daño directo de reflejo (no activa efectos de munición equipada como curación/sifón)
            if (enemy.shield >= finalDamage) enemy.shield -= finalDamage;
            else { enemy.hp -= (finalDamage - enemy.shield); enemy.shield = 0; }
        } else {
            // Aplicar efectos de impacto declarativos de munición al enemigo o atacante (heal, siphon, speed_buff, slow, silence, stun, bleed, poison...)
            const impactResult = applyAmmoImpactMechanicsToEnemy(enemy, ammoConfig, p, io, finalDamage, state);
            finalDamage = impactResult.finalDamage;

            const hadDamageBeforeCombo = finalDamage > 0;
            const comboRes = comboSystem.processAmmoCombos({
                attacker: p,
                target: enemy,
                isPvP: false,
                ammoType: activeAmmo,
                currentDamage: finalDamage,
                io,
                state,
                attackerSocket: socket
            });
            if (hadDamageBeforeCombo) {
                finalDamage += comboRes.bonusDamage;
                if (p._ultExecuteDmgPct > 0 && enemy.maxHp > 0 && (enemy.hp / enemy.maxHp) < 0.4) {
                    finalDamage = Math.round(finalDamage * (1 + p._ultExecuteDmgPct / 100));
                }
            }

            if (enemy.reflectActive) {
                const reflectMult = enemy.reflectMult !== undefined ? enemy.reflectMult : 0.8;
                const reflectedDmg = Math.round(finalDamage * reflectMult);
                if (reflectedDmg > 0 && !p.isInvulnerable && !p.inStrangeDimension) {
                    const splitRef = computeSplitDamage(p, reflectedDmg);
                    if (p.shield >= reflectedDmg) p.shield -= reflectedDmg;
                    else { p.hp -= (reflectedDmg - p.shield); p.shield = 0; }
                    recordPlayerCombat(p, state);
                    combatTracker.trackDamageTaken(socket.id, enemyId, reflectedDmg, 'reflect', state, {
                        attackerName: enemy.name || state.SERVER_CONFIG?.enemyModels?.[enemy.type]?.name || null,
                        attackerKind: 'enemy',
                        sourceId: 'reflect',
                        sourceName: 'Reflejo de Daño',
                        sourceCategory: 'reflect',
                        shieldDmg: splitRef.shieldDmg,
                        hpDmg: splitRef.hpDmg
                    });
                    if (p.hp <= 0) {
                        p.hp = 0;
                        if (!p.isDead) {
                            p.isDead = true;
                            checkAndProcessDeathDrop(p, io, state);
                        }
                    }
                    
                    socket.emit('environmentDamage', { damage: reflectedDmg });
                    
                    io.to(`zone_${p.zone}`).emit('playerStatSync', { 
                        id: socket.id, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield), 
                        maxHp: p.maxHp, maxShield: p.maxShield, isDead: p.isDead,
                        isInvulnerable: !!p.isInvulnerable, isInvisible: !!p.isInvisible
                    });
                    
                    socket.emit('combatLog', `⚠️ ¡Daño reflejado! Recibiste ${reflectedDmg} de daño.`);
                    
                    io.to(`zone_${p.zone}`).emit('serverEnemyAction', {
                        id: enemy.id,
                        action: "reflect_trigger",
                        targetId: socket.id,
                        damage: reflectedDmg
                    });
                }
            }

            if (enemy.shield >= finalDamage) enemy.shield -= finalDamage;
            else { enemy.hp -= (finalDamage - enemy.shield); enemy.shield = 0; }
            combatTracker.trackDamageDealt(socket.id, enemyId, finalDamage, 'pve', state);

            // v400.60: Registro de daño individual por jugador al enemigo (usado en mecánicas tipo "burrow" al elegir target "más daño hace")
            if (!enemy.playerDamage) enemy.playerDamage = {};
            enemy.playerDamage[socket.id] = (enemy.playerDamage[socket.id] || 0) + finalDamage;

            // Sistema de Agro AAA: Generación de amenaza por daño
            if (enemy.threatTable && finalDamage > 0) {
                enemy.threatTable.addDamageThreat(socket.id, finalDamage, p);
            }
        }
        
        enemy.lastHit = Date.now();
        enemy.lastHitter = socket.id;
        recordPlayerCombat(p, state);

        socket.emit('enemyDamaged', {
            id: enemyId,
            hp: Math.max(0, enemy.hp),
            shield: enemy.shield,
            bulletId,
            damage: finalDamage,
            vulnerable: isEnemyVulnerable,
            vulnerabilityMult: activeVulnMult
        });

        if (enemy.hp <= 0 && !enemy.isDeadProcessed) {
            handleEnemyDeath(enemyId, io, state, socket.id);
        }
    });

    // IMPACTO DE MUNICIÓN DE ENEMIGO/BOSS SOBRE OTRO ENEMIGO FUERA DE COMBATE
    // Autoridad del servidor: si el enemigo ya está en combate, se ignora (la bala lo atraviesa).
    socket.on('enemyWakeByEnemy', (data) => {
        const p = state.players[socket.id];
        if (!p || p.isDead || !state.SERVER_CONFIG) return;
        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        const enemyId = data && data.enemyId ? String(data.enemyId) : '';
        const attackerId = data && data.attackerId ? String(data.attackerId) : '';
        if (!enemyId || !attackerId || enemyId === attackerId) return;

        const enemy = state.enemies[enemyId];
        if (!enemy || enemy.hp <= 0 || enemy.isDeadProcessed) return;
        if (String(enemy.zone) !== String(p.zone)) return;

        // Si el enemigo ya está en combate, no hacer nada (la munición debe atravesarlo)
        if (isEnemyInCombat(enemy)) return;

        const now = Date.now();
        if (enemy._lastWakeByEnemy && (now - enemy._lastWakeByEnemy) < 250) return;

        const attacker = state.enemies[attackerId];
        if (!attacker || attacker.hp <= 0 || String(attacker.zone) !== String(enemy.zone)) return;

        const isValidTargetPlayer = (cand) => (
            cand &&
            cand.socketId &&
            !cand.isDead &&
            !cand.isInvisible &&
            !cand.inStrangeDimension &&
            String(cand.zone) === String(enemy.zone)
        );

        let targetPlayer = null;
        if (attacker.currentTarget && isValidTargetPlayer(attacker.currentTarget)) {
            targetPlayer = attacker.currentTarget;
        } else if (attacker.ai && attacker.ai.activeTarget && isValidTargetPlayer(attacker.ai.activeTarget)) {
            targetPlayer = attacker.ai.activeTarget;
        } else if (attacker.lastHitter && isValidTargetPlayer(state.players[attacker.lastHitter])) {
            targetPlayer = state.players[attacker.lastHitter];
        } else if (attacker.threatTable && typeof attacker.threatTable.getTopThreatTarget === 'function') {
            const topThreat = attacker.threatTable.getTopThreatTarget(state.players);
            if (isValidTargetPlayer(topThreat)) targetPlayer = topThreat;
        } else if (isValidTargetPlayer(p)) {
            targetPlayer = p;
        }

        if (!targetPlayer) return;
        enemy._lastWakeByEnemy = now;
        wakeEnemy(enemy, targetPlayer.socketId, targetPlayer, state, now, { addPullThreat: true, recordPlayer: true });
    });

    // DAÑO POR ENEMIGO
    socket.on('playerHitByEnemy', (data) => {
        if (!data || typeof data !== 'object') return;
        const p = state.players[socket.id];
        if (p && !p.isDead && state.SERVER_CONFIG) {
            if (p.isInvulnerable || p.inStrangeDimension) return;
            if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

            const attackerType = data.attackerType || 'enemy';
            if (attackerType === 'remote' || attackerType === 'player') return;

            const attackerIdCheck = data.attackerId || data.enemyId || data.senderId;
            if (attackerIdCheck && state.enemies[attackerIdCheck] && !isSameZone(p.zone, state.enemies[attackerIdCheck].zone)) {
                return;
            }
            
            // v371.1: Resolución autoritativa del tipo de enemigo en el servidor para evitar desincronización por anti-cheat
            const attackerId = data.attackerId || data.enemyId || data.senderId;
            const isClone = attackerId && attackerId.startsWith('clone_');
            
            let enemyType = 1;
            if (attackerId && state.enemies[attackerId]) {
                enemyType = state.enemies[attackerId].type;
            } else if (data.enemyType !== undefined) {
                enemyType = data.enemyType;
            }
            
            let cfg = state.SERVER_CONFIG && state.SERVER_CONFIG.enemyModels ? state.SERVER_CONFIG.enemyModels[enemyType.toString()] : null;
            if (!cfg && enemyType !== undefined && state.SERVER_CONFIG && state.SERVER_CONFIG.enemyModels) {
                const baseKey = enemyType.toString().split('-')[0].trim();
                if (state.SERVER_CONFIG.enemyModels[baseKey]) {
                    cfg = state.SERVER_CONFIG.enemyModels[baseKey];
                }
            }
            
            let dmg = data.damage || 0;

            // v410: ROBADOR DE ESCUDO (shield_steal) - El impacto no hace daño,
            // crea el vínculo de robo de escudo en el enemigo (autoritativo)
            if (attackerType === 'enemy' && data.bulletType === 'shield_steal') {
                const attackerEnemy = state.enemies[attackerId];
                if (attackerEnemy && attackerEnemy.ai && typeof attackerEnemy.ai._onEnemyShieldStealHit === 'function') {
                    const cfg = state.SERVER_CONFIG.enemyModels[enemyType];
                    let mech = null;
                    if (cfg && cfg.defenseMechanics && Array.isArray(cfg.defenseMechanics)) {
                        mech = cfg.defenseMechanics.find(m => m.type === 'shield_steal') || null;
                    }
                    const mId = attackerEnemy._shieldStealMId || 'def_shield_steal';
                    attackerEnemy.ai._onEnemyShieldStealHit(p.socketId, mech, mId, Date.now(), io, state);
                    recordPlayerCombat(p, state);
                }
                return;
            }

            // v412: ROBADOR DE VIDA (life_steal) - El impacto no hace daño,
            // crea el vínculo de robo de vida en el enemigo (autoritativo)
            if (attackerType === 'enemy' && data.bulletType === 'life_steal') {
                const attackerEnemy = state.enemies[attackerId];
                if (attackerEnemy && attackerEnemy.ai && typeof attackerEnemy.ai._onEnemyLifeStealHit === 'function') {
                    const cfg = state.SERVER_CONFIG.enemyModels[enemyType];
                    let mech = null;
                    if (cfg && cfg.defenseMechanics && Array.isArray(cfg.defenseMechanics)) {
                        mech = cfg.defenseMechanics.find(m => m.type === 'life_steal') || null;
                    }
                    const mId = attackerEnemy._lifeStealMId || 'def_life_steal';
                    attackerEnemy.ai._onEnemyLifeStealHit(p.socketId, mech, mId, Date.now(), io, state);
                    recordPlayerCombat(p, state);
                }
                return;
            }

            // v410: POLIMORFIA - Aplicar estado de transformación al impacto
            if (attackerType === 'enemy' && data.bulletType === 'polymorph') {
                const attackerEnemy = state.enemies[attackerId];
                if (attackerEnemy) {
                    // Buscar la mecánica polymorph en el enemigo para obtener la configuración
                    const cfg = state.SERVER_CONFIG.enemyModels[enemyType];
                    let matchingMech = null;
                    if (cfg && cfg.mechanics) {
                        matchingMech = cfg.mechanics.find(m => m.type === 'polymorph');
                    }
                    
                    const polyDuration = matchingMech ? matchingMech.polyDuration || 4000 : (data.polyDuration || 4000);
                    // Si encontramos la config, la usamos. Si no, usamos el fallback del cliente (true = no bloquear)
                    const canMove = matchingMech ? (matchingMech.canMove !== undefined ? matchingMech.canMove : false) : (data.polyCanMove !== undefined ? !!data.polyCanMove : false);
                    const canUseSkills = matchingMech ? (matchingMech.canUseSkills !== undefined ? matchingMech.canUseSkills : true) : (data.polyCanUseSkills !== undefined ? !!data.polyCanUseSkills : true);
                    
                    // Aplicar estado de polimorfia
                    p.isPolymorphed = true;
                    p.polyEndTime = Date.now() + polyDuration;
                    p.polyCanMove = canMove;
                    p.polyCanUseSkills = canUseSkills;
                    
                    // Sincronizar al cliente
                    io.to(`zone_${p.zone}`).emit('playerStatSync', {
                        id: p.socketId,
                        isPolymorphed: true,
                        polymorphed: true,
                        polyEndTime: p.polyEndTime,
                        polyDuration: polyDuration, // Duración configurada original
                        polyCanMove: p.polyCanMove,
                        polyCanUseSkills: p.polyCanUseSkills
                    });
                    
                    // Si hay daño configurado, aplicarlo
                    if (matchingMech && matchingMech.bulletDamage > 0) {
                        dmg = matchingMech.bulletDamage;
                    } else {
                        dmg = 0; // Polimorfia pura sin daño
                    }
                    
                    io.to(p.socketId).emit('gameNotification', { 
                        msg: `🟦 ¡Has sido transformado en un cubo! Duración: ${polyDuration}ms`, 
                        type: "warning" 
                    });
                    
                    recordPlayerCombat(p, state);
                }
                return;
            }

            // v413: EJECUCIÓN DIRECTA (Execution / Death) - si la calavera impacta, muerte instantánea.
            // Ignora escudo y vida: el jugador es limpiado (hp=0, shield=0, isDead=true).
            if (attackerType === 'enemy' && data.bulletType === 'execution') {
                const attackerEnemy = state.enemies[attackerId];
                if (attackerEnemy && !p.isDead) {
                    // Reset de slow/stun de somnolencia por si existía
                    p.isSlowed = false; p.slowPoints = 0; p.slowEndTime = 0;
                    io.to(p.socketId).emit('slowState', { active: false, isSleep: false });

                    recordPlayerDamageHit(p, {
                        attackerId,
                        attackerKind: 'enemy',
                        sourceId: 'execution',
                        sourceName: 'Ejecución Mortal',
                        sourceCategory: 'mechanic',
                        shieldDmg: Math.max(0, Math.round(p.shield || 0)),
                        hpDmg: Math.max(1, Math.round(p.hp || 0))
                    }, state);

                    p.hp = 0;
                    p.shield = 0;
                    p.isDead = true;
                    p.isStunned = true;
                    p.stunEndTime = Date.now() + 4000;

                    io.to(p.socketId).emit('stunState', { active: true, duration: 4000, isSleep: false });
                    io.to(p.socketId).emit('gameNotification', { msg: '☠️ ¡Ejecución directa! Has sido ejecutado por una calavera.', type: 'error' });

                    checkAndProcessDeathDrop(p, io, state);

                    io.to(`zone_${p.zone}`).emit('playerStatSync', {
                        id: p.socketId, hp: 0, shield: 0,
                        maxHp: p.maxHp, maxShield: p.maxShield,
                        isDead: p.isDead, isStunned: true
                    });
                }
                recordPlayerCombat(p, state);
                return;
            }

            if (attackerType === 'enemy') {
                if (!cfg && state.SERVER_CONFIG && state.SERVER_CONFIG.enemyModels) {
                    cfg = state.SERVER_CONFIG.enemyModels[enemyType] || state.SERVER_CONFIG.enemyModels[enemyType.toString()];
                }
                let baseDmg = isClone ? 0 : (data.baseDamage !== undefined ? Number(data.baseDamage) : (data.damage !== undefined ? Number(data.damage) : 0));
                let matchedMechDmg = null;
                
                if (!isClone && cfg && cfg.mechanics) {
                    const searchType = data.bulletType === 'orbital_mine' ? 'orbital_strike' : (data.mechType || data.bulletType);
                    
                    // 1. Buscar primero por mId explícito si el proyectil lo envió
                    let matchingMech = null;
                    if (data.mId && Array.isArray(cfg.mechanics)) {
                        const mIdx = parseInt(data.mId.toString().replace('atk_', '').replace('mech_', '').replace('def_', ''));
                        if (!isNaN(mIdx) && cfg.mechanics[mIdx]) {
                            matchingMech = cfg.mechanics[mIdx];
                        }
                    }
                    
                    // 2. Si no, buscar por tipo de mecánica (o searchType)
                    if (!matchingMech && searchType) {
                        matchingMech = cfg.mechanics.find(m => m.type === searchType);
                    }

                    // 3. Si aún no coincide, buscar si alguna mecánica tiene un daño coincidente con baseDamage o damage
                    if (!matchingMech && (data.baseDamage !== undefined || data.damage !== undefined)) {
                        const targetDmg = data.baseDamage !== undefined ? Number(data.baseDamage) : Number(data.damage);
                        matchingMech = cfg.mechanics.find(m => {
                            const bDmg = m.bulletDamage !== undefined ? m.bulletDamage : m.damage;
                            return bDmg !== undefined && Math.abs(Number(bDmg) - targetDmg) <= 1;
                        });
                    }
                    
                    if (matchingMech) {
                        if (matchingMech.type === 'spin_ring') {
                            matchedMechDmg = matchingMech.damage !== undefined ? matchingMech.damage : 100;
                        } else if (matchingMech.bulletDamage !== undefined) {
                            matchedMechDmg = matchingMech.bulletDamage;
                        } else if (matchingMech.damage !== undefined) {
                            matchedMechDmg = matchingMech.damage;
                        }
                    }
                }
                
                if (matchedMechDmg !== null) {
                    baseDmg = matchedMechDmg;
                }
                
                // v266.550: Registrar éxito del enemigo para reglas de persecución
                const attackerId = data.attackerId || data.enemyId || data.senderId;
                if (attackerId && state.enemies[attackerId]) {
                    state.enemies[attackerId].lastSuccessHit = Date.now();
                }

                // v266.999: Blindaje de Daño Ambiental (Permitir daño x2, x3 si el mapa es extremo)
                const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                const mapCfg = maps[p.zone] || maps[p.zone.toString()];
                const extremeAggro = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'extreme_aggression') : null;
                const multiplicadorMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'multiplicador') : null;
                const multiplicadorMult = multiplicadorMech ? (parseFloat(multiplicadorMech.multiplier) || 1) : 1;
                const damageMult = (extremeAggro ? (parseFloat(extremeAggro.damageMult) || 1) : 1) * multiplicadorMult;
                
                const authorizedMaxDmg = baseDmg * damageMult;

                // El daño recibido no puede ser inferior al daño real del enemigo (anti-GodMode/anti-mitigación hack)
                // a menos que sea 0 por invulnerabilidad o si es un clon
                if (p.isInvulnerable || isClone) {
                    dmg = 0;
                } else {
                    // Validar si el daño reportado por el cliente coincide legítimamente con alguna mecánica configurada del enemigo
                    let isLegitMechanicDamage = false;
                    if (matchedMechDmg !== null) {
                        const expDmg = matchedMechDmg * damageMult;
                        if (Math.abs(dmg - expDmg) <= 2 || Math.abs(dmg - matchedMechDmg) <= 2) {
                            isLegitMechanicDamage = true;
                        }
                    }
                    if (!isLegitMechanicDamage && cfg && cfg.mechanics && Array.isArray(cfg.mechanics)) {
                        for (const m of cfg.mechanics) {
                            const mDmg = (m.bulletDamage !== undefined ? m.bulletDamage : m.damage);
                            if (mDmg !== undefined) {
                                const mDmgWithMult = Number(mDmg) * damageMult;
                                if (Math.abs(dmg - mDmgWithMult) <= 2 || Math.abs(dmg - Number(mDmg)) <= 2) {
                                    isLegitMechanicDamage = true;
                                    break;
                                }
                            }
                        }
                    }

                    if (isLegitMechanicDamage) {
                        // Daño legítimo proveniente de mecánica configurada: autorizar el daño real
                    } else if (dmg < authorizedMaxDmg * 0.9 || dmg > (authorizedMaxDmg + 5)) {
                        dmg = authorizedMaxDmg;
                    }
                }

                // v266.250: Verificación de Tipo de Bala (Solo aplica slow si la bala coincide y no es clon)
                if (cfg && !isClone) {
                    let sAmount = 0;
                    let sDuration = 0;
                    let stunDuration = 0;
                    let isPct = false;

                    // Buscar la mecánica específica que corresponde a la bala que impactó
                    if (cfg.mechanics) {
                        const matchingMech = cfg.mechanics.find(m => m.type === data.bulletType);
                        if (matchingMech) {
                            if (matchingMech.type === "spin_ring") {
                                if (matchingMech.applySlow) {
                                    sAmount = matchingMech.slowPercentage || 0;
                                    sDuration = matchingMech.slowDuration || 0;
                                    isPct = !!matchingMech.slowIsPercentage;
                                }
                            } else {
                                sAmount = matchingMech.slowAmount || 0;
                                sDuration = matchingMech.slowDuration || 0;
                                stunDuration = matchingMech.stunDuration || 0;
                            }
                        }
                    }

                    // Fallback a la raíz si no hay mecánicas modulares (retrocompatibilidad)
                    if (sAmount === 0 && cfg.slowAmount > 0 && data.bulletType !== "spin_ring") {
                        sAmount = cfg.slowAmount;
                        sDuration = cfg.slowDuration || 3000;
                    }

                    if (sAmount > 0) {
                        p.isSlowed = true;
                        p.slowPoints = sAmount;
                        p.lastSlowTime = Date.now();
                        p.slowEndTime = Date.now() + sDuration;
                        p.slowIsPercentage = isPct;
                        
                        io.to(p.socketId).emit('slowState', { active: true, amount: sAmount, isPercentage: isPct, duration: sDuration });
                    }
                }

                // Otorgar el buff de velocidad al enemigo cuando el orbe spin_ring golpea al jugador
                if (data.bulletType === "spin_ring" && attackerId && state.enemies[attackerId]) {
                    const enemyObj = state.enemies[attackerId];
                    if (cfg && cfg.mechanics) {
                        const matchingMech = cfg.mechanics.find(m => m.type === "spin_ring");
                        if (matchingMech) {
                            const speedBuffAmount = matchingMech.speedBuffAmount !== undefined ? matchingMech.speedBuffAmount : 150;
                            const speedBuffDuration = matchingMech.speedBuffDuration !== undefined ? matchingMech.speedBuffDuration : 3000;
                            
                            if (speedBuffAmount > 0 && speedBuffDuration > 0) {
                                enemyObj.spinSpeedBuffActive = true;
                                enemyObj.spinSpeedBuffAmount = speedBuffAmount;
                                enemyObj.spinSpeedBuffEndTime = Date.now() + speedBuffDuration;
                                
                                io.to(`zone_${p.zone}`).emit('serverEnemyAction', {
                                    id: enemyObj.id,
                                    action: "speed_buff",
                                    duration: speedBuffDuration,
                                    speedBonus: speedBuffAmount
                                });
                            }
                        }
                    }
                }

                // v268.900 / v920.0: Lógica de Gancho del Jefe/Enemigo (Hook Pull Autoritativo)
                if (data.bulletType === "hook") {
                    const attackerId = data.attackerId || data.enemyId || data.senderId;
                    const attacker = state.enemies[attackerId];
                    if (attacker) {
                        const mech = cfg.mechanics ? cfg.mechanics.find(m => m.type === "hook") : null;
                        const pullSpeed = Math.max(1200, Number(mech?.pullSpeed) || 1500);
                        
                        // Inmovilidad TOTAL del atacante durante el lanzamiento
                        attacker.isHooking = true;
                        
                        // Cancelar cualquier arrastre previo
                        if (p._hookPullTimer) {
                            clearTimeout(p._hookPullTimer);
                            p._hookPullTimer = null;
                        }

                        // Calcular posición destino exacta (al lado del atacante, a 110px de distancia)
                        const startX = p.x;
                        const startY = p.y;
                        const angleFromAttacker = Math.atan2(p.y - attacker.y, p.x - attacker.x);
                        const pullDist = 110;
                        const targetX = attacker.x + Math.cos(angleFromAttacker) * pullDist;
                        const targetY = attacker.y + Math.sin(angleFromAttacker) * pullDist;
                        const dist = Math.hypot(targetX - startX, targetY - startY);
                        const pullDurationMs = Math.min(1500, Math.max(100, Math.round((dist / pullSpeed) * 1000)));

                        const pullId = Date.now() + '_' + Math.random();
                        p._activeHookPull = {
                            id: pullId,
                            startX: startX,
                            startY: startY,
                            targetX: targetX,
                            targetY: targetY,
                            speed: pullSpeed,
                            startTime: Date.now(),
                            duration: pullDurationMs,
                            attackerId: attacker.id
                        };

                        // STUN UNIFICADO (Desde el impacto hasta el final de la penalización)
                        const stunDur = Number(data.stunDuration || mech?.stunDuration || 1500);
                        p.isStunned = true;
                        p.stunEndTime = Date.now() + pullDurationMs + stunDur;

                        // Emitir el tirón con los datos sincronizados completos para el cliente
                        io.to(`zone_${p.zone}`).emit('hookPulled', { 
                            victimId: p.socketId, 
                            attackerId: attacker.id,
                            pullSpeed: pullSpeed,
                            targetX: targetX,
                            targetY: targetY,
                            duration: pullDurationMs
                        });

                        io.to(p.socketId).emit('stunState', { active: true, duration: pullDurationMs + stunDur });

                        // Programar el fin del tirón (Atracción física autoritativa)
                        p._hookPullTimer = setTimeout(() => {
                            p._hookPullTimer = null;
                            if (!state.players[socket.id] || p.isDead) return;
                            if (!p._activeHookPull || p._activeHookPull.id !== pullId) return;

                            p._activeHookPull = null;
                            p.x = targetX;
                            p.y = targetY;
                            p.justBlinked = true;
                            p.authorizedTeleport = { x: targetX, y: targetY, zone: p.zone, timestamp: Date.now() };
                            p.lastMoveTime = Date.now();

                            // Sincronizar posición autoritativa en el socket de la víctima
                            socket.emit('playerStatSync', {
                                id: socket.id,
                                x: p.x,
                                y: p.y,
                                hp: p.hp,
                                shield: p.shield,
                                maxHp: p.maxHp,
                                maxShield: p.maxShield,
                                spheres: p.spheres || []
                            });

                            // Notificar a todos en la zona de la nueva posición del jugador arrastrado
                            io.to(`zone_${p.zone}`).emit('playerMoved', {
                                id: socket.id,
                                x: p.x,
                                y: p.y,
                                rotation: p.rotation || 0
                            });
                            
                            // Espera configurable del bicho tras conectar el gancho
                            const postWait = mech?.postHookWaitMs || 500;
                            if (attacker._hookSafetyTimeout) {
                                clearTimeout(attacker._hookSafetyTimeout);
                                attacker._hookSafetyTimeout = null;
                            }

                            setTimeout(() => {
                                attacker.isHooking = false;
                            }, postWait);
                        }, pullDurationMs + 30);
                    }
                }
            }

            if (p.isAsleep && p.sleepWakeOnDamage !== false) {
                dmg = dmg * (p.nightmareMultiplier || 2.0);
                p.isAsleep = false;
                p.isStunned = false;
                p.sleepEndTime = 0;
                p.sleepDmgPerSecond = 0;
                io.to(p.socketId).emit('stunState', { active: false });
                io.to(p.socketId).emit('gameNotification', { msg: "💥 ¡PESADILLA! Te despertás abruptamente tras recibir daño extra.", type: "warning" });
            }

            if (p.isInvulnerable || p.inStrangeDimension) dmg = 0;
            if (dmg > 0 && p.ultDmgReductionUntil && p.ultDmgReductionUntil > Date.now()) {
                dmg = Math.round(dmg * Math.max(0.2, 1.0 - ((p.ultDmgReductionPct || 30) / 100)));
            }

            const dmgTakenFinal = dmg;
            const splitPve = computeSplitDamage(p, dmgTakenFinal);
            if (p.shield >= dmg) p.shield -= dmg;
            else { p.hp -= (dmg - p.shield); p.shield = 0; }
            if (dmgTakenFinal > 0) {
                combatTracker.trackDamageTaken(socket.id, attackerId, dmgTakenFinal, 'pve', state, {
                    attackerKind: 'enemy',
                    sourceId: data.bulletType || 'laser',
                    sourceCategory: 'mechanic',
                    shieldDmg: splitPve.shieldDmg,
                    hpDmg: splitPve.hpDmg
                });
                // Sistema de Agro AAA: Tanqueo y Mitigación activa generan amenaza masiva
                const attackerEnemy = state.enemies ? state.enemies[attackerId] : null;
                if (attackerEnemy && attackerEnemy.threatTable) {
                    attackerEnemy.threatTable.addTankingThreat(socket.id, dmgTakenFinal, p);
                }
            }
            if (p.hp <= 0) {
                p.hp = 0;
                p.isDead = true;
                checkAndProcessDeathDrop(p, io, state);
                // Sistema de Agro AAA: Limpiar agro de jugador muerto en todos los enemigos de la zona
                if (state && state.enemies) {
                    for (const eid in state.enemies) {
                        const eObj = state.enemies[eid];
                        if (eObj && eObj.threatTable && String(eObj.zone) === String(p.zone)) {
                            eObj.threatTable.clearTarget(socket.id);
                        }
                    }
                }
            }
            recordPlayerCombat(p, state);
            p.regenDelay = (attackerType === 'remote') ? 15000 : 5000;
            
            io.to(`zone_${p.zone}`).emit('playerStatSync', { 
                id: socket.id, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield), 
                maxHp: p.maxHp, maxShield: p.maxShield, isDead: p.isDead,
                isInvulnerable: p.isInvulnerable, isInvisible: p.isInvisible // v245.93: Blindaje de Sigilo en PvE
            });
        }
    });

    // PVP: DAÑO ENTRE JUGADORES
    socket.on('playerHitByPlayer', (data) => {
        if (!data || typeof data !== 'object') return;
        const victim = state.players[data.victimId];
        const attacker = state.players[socket.id];
        
        if (victim && attacker && !victim.isDead && !attacker.isDead) {
            if (!isSameZone(attacker.zone, victim.zone)) return;
            if (isSafeZone(attacker.zone, state.SERVER_CONFIG) || isSafeZone(victim.zone, state.SERVER_CONFIG)) return;

            console.log(`[PVP-HIT-IN] ${attacker.user} (pvpEnabled: ${attacker.pvpEnabled}) atacó a ${victim.user} (pvpEnabled: ${victim.pvpEnabled}, isInvulnerable: ${victim.isInvulnerable}) | Daño: ${data.damage}`);
            if (victim.pvpEnabled && attacker.pvpEnabled) {
                // v314.0: Rate Limiting de Impactos en PvP (Anti-Cheat Instakill)
                const now = Date.now();
                attacker.lastPvpHitTimes = attacker.lastPvpHitTimes || {};
                const lastPvpHit = attacker.lastPvpHitTimes[data.victimId] || 0;
                const minPvpHitCooldown = 200; // 200ms mínimo entre golpes PvP al mismo objetivo
                if (now - lastPvpHit < minPvpHitCooldown && !attacker.isAdmin) {
                    return;
                }
                attacker.lastPvpHitTimes[data.victimId] = now;

                if (victim.isInvulnerable || victim.inStrangeDimension || attacker.inStrangeDimension) {
                    // v270.20: Enviar actualización de stats reales correctivas de la víctima a todos en la zona (incluyendo el atacante)
                    // para reajustar/corregir cualquier daño predictivo de 100 local en sus clientes
                    io.to(`zone_${victim.zone}`).emit('playerStatSync', {
                        id: data.victimId,
                        hp: Math.ceil(victim.hp),
                        shield: Math.ceil(victim.shield),
                        maxHp: victim.maxHp,
                        maxShield: victim.maxShield,
                        isDead: victim.isDead,
                        isInvulnerable: true,
                        isInvisible: victim.isInvisible
                    });
                    return;
                }

                // v270.0: Validación de Distancia en PvP
                const dist = Math.hypot(attacker.x - victim.x, attacker.y - victim.y);
                if (dist > 1800) {
                    Logger.warn('SECURITY', `Intento de PvP a distancia inválida: [${attacker.user}] -> [${victim.user}] (Distancia: ${Math.round(dist)}px)`);
                    return;
                }

                // v650.0: Bloqueo de fuego amigo en party (PVP obligatorio)
                const attackerAmmoTypeEarly = attacker.selectedAmmo || 'laser';
                const victimMapCfgEarly = state.SERVER_CONFIG?.mapsConfig?.[String(victim.zone)] || state.SERVER_CONFIG?.mapsConfig?.[victim.zone] || null;
                const friendlyFireEarly = isFriendlyFireEnabled(victimMapCfgEarly);
                const samePartyEarly = areInSamePartyBySocket(socket.id, data.victimId, state);
                if (samePartyEarly && !friendlyFireEarly) {
                    // Solo la munición curativa (buff) puede afectar a la party; el resto (daño/debuffs) se bloquea
                    if (attackerAmmoTypeEarly !== 'heal') {
                        io.to(`zone_${victim.zone}`).emit('playerStatSync', {
                            id: data.victimId, hp: Math.ceil(victim.hp), shield: Math.ceil(victim.shield),
                            maxHp: victim.maxHp, maxShield: victim.maxShield, isDead: victim.isDead,
                            isInvisible: victim.isInvisible, isInvulnerable: !!victim.isInvulnerable
                        });
                        socket.emit('gameNotification', { msg: "🛡️ Fuego aliado bloqueado: no puedes dañar a tu party (solo curas/buffs).", type: "warning" });
                        return;
                    }
                    // Si es heal, dejar pasar al flujo normal de curación abajo
                }

                // Bloqueo de fuego amigo en clan (PVP obligatorio)
                const friendlyFireClanEarly = victimMapCfgEarly && victimMapCfgEarly.friendlyFireClan !== undefined ? !!victimMapCfgEarly.friendlyFireClan : false;
                const sameClanEarly = !!(attacker.clanId && victim.clanId && String(attacker.clanId) === String(victim.clanId));
                if (sameClanEarly && !friendlyFireClanEarly) {
                    // Solo la munición curativa (buff) puede afectar al clan; el resto (daño/debuffs) se bloquea
                    if (attackerAmmoTypeEarly !== 'heal') {
                        io.to(`zone_${victim.zone}`).emit('playerStatSync', {
                            id: data.victimId, hp: Math.ceil(victim.hp), shield: Math.ceil(victim.shield),
                            maxHp: victim.maxHp, maxShield: victim.maxShield, isDead: victim.isDead,
                            isInvisible: victim.isInvisible, isInvulnerable: !!victim.isInvulnerable
                        });
                        socket.emit('gameNotification', { msg: "🛡️ Fuego aliado bloqueado: no puedes dañar a miembros de tu clan (solo curas/buffs).", type: "warning" });
                        return;
                    }
                }

                // Calcular daño teórico máximo para el atacante
                let baseDmg = 100;
                if (attacker.equipped && attacker.equipped.w) {
                    attacker.equipped.w.forEach(item => {
                        let baseVal = item.base || 0;
                        if (!baseVal && state.SERVER_CONFIG && state.SERVER_CONFIG.shopItems && state.SERVER_CONFIG.shopItems.weapons) {
                            const masterItem = state.SERVER_CONFIG.shopItems.weapons.find(w => String(w.id) === String(item.id));
                            if (masterItem) baseVal = masterItem.base || 0;
                        }
                        baseDmg += Number(baseVal) || 0;
                    });
                }

                // Determinar multiplicador de munición seleccionada por el atacante
                const attackerAmmoType = data.bulletType || attacker.selectedAmmo || 'laser';
                const mults = state.SERVER_CONFIG.ammoMultipliers[attackerAmmoType] || state.SERVER_CONFIG.ammoMultipliers[attacker.selectedAmmo || 'laser'] || [1];
                let maxMultiplier = (mults && mults[0] !== undefined) ? mults[0] : 1;
                
                // Modificador de daño desde escudos y motores (dmgMod)
                let dmgModFlat = 0;
                let dmgModPct = 0;
                if (attacker.equipped) {
                    ['s', 'e'].forEach(cat => {
                        if (Array.isArray(attacker.equipped[cat])) {
                            attacker.equipped[cat].forEach(item => {
                                const mod = readDmgMod(item);
                                if (mod.type === 'flat') dmgModFlat += mod.val;
                                else dmgModPct += mod.val;
                            });
                        }
                    });
                }
                const dmgModMult = 1.0 + (dmgModPct / 100);
                let weaponTalentBonus = 0;
                if (attacker._talentBonuses && attacker.equipped && Array.isArray(attacker.equipped.w)) {
                    attacker.equipped.w.forEach(w => {
                        if (w && w.id && attacker._talentBonuses[`weapon:${w.id}:base`]) {
                            weaponTalentBonus += Number(attacker._talentBonuses[`weapon:${w.id}:base`]) || 0;
                        }
                    });
                    weaponTalentBonus += Number(attacker._talentBonuses.weapon_equip_pct) || 0;
                }
                let ammoTalentBonus = 0;
                if (attacker._talentBonuses) {
                    ammoTalentBonus = Number(attacker._talentBonuses[`ammo:${attackerAmmoType}:damage`]) || Number(attacker._talentBonuses[`ammo:${attackerAmmoType}:dmg_pct`]) || 0;
                }
                const ultDmgBuff = (attacker.ultDamageBuffUntil && attacker.ultDamageBuffUntil > Date.now()) ? ((attacker.ultDamageBuffPct || 25) / 100) : 0;
                const talentDmgMultBase = 1.0 + (attacker._talentBonuses?.laser_dmg_pct || 0) + (attacker._talentBonuses?.dmg_pct || 0) + weaponTalentBonus + ammoTalentBonus;

                const finalMaxTheoreticalDamage = (baseDmg * maxMultiplier + dmgModFlat) * dmgModMult * talentDmgMultBase;
                const maxAllowedDmg = finalMaxTheoreticalDamage * 1.5; // 50% extra para críticos/buffs del cliente (antes del buff autoritativo de Definitiva)

                const hasValidPvpReflect = !!(attacker.reflectActive && attacker.reflectEndTime && now <= (attacker.reflectEndTime + 1500));
                const isReflect = !!data.isReflect && (hasValidPvpReflect || attacker.isAdmin);
                if (data.isReflect && !isReflect) {
                    Logger.warn('SECURITY', `Bypass isReflect bloqueado en playerHitByPlayer para [${attacker.user}] (sin REFLECT-OMEGA activo).`);
                }
                const rawPvpDmg = parseFloat(data.damage);
                if (!Number.isFinite(rawPvpDmg) || rawPvpDmg <= 0) return;
                let dmg = rawPvpDmg;
                const effectiveMaxPvpDmg = isReflect ? (maxAllowedDmg * 2.5) : maxAllowedDmg;
                if (dmg > effectiveMaxPvpDmg && !attacker.isAdmin) {
                    Logger.warn('SECURITY', `Daño PvP excedido de [${attacker.user}] a [${victim.user}]: reportado ${dmg}, máx permitido ${Math.round(effectiveMaxPvpDmg)} (reflect: ${isReflect})`);
                    dmg = effectiveMaxPvpDmg; // Truncar al máximo permitido
                }
                if (ultDmgBuff > 0 && dmg > 0 && !isReflect) {
                    dmg = Math.round(dmg * (1 + ultDmgBuff));
                }
                
                const attackerAmmoTier = 0;
                const attackerAmmoList = state.SERVER_CONFIG.shopItems?.ammo?.[attackerAmmoType] || state.SERVER_CONFIG.shopItems?.ammo?.[attacker.selectedAmmo || 'laser'] || [];
                const attackerAmmoConfig = attackerAmmoList[0] || {};

                if (isReflect) {
                    // Daño directo de reflejo en PvP (no activa curación ni sifones de la munición del atacante)
                    // dmg sigue intacto para aplicarse a la víctima abajo
                } else {
                    // Aplicar efectos de impacto declarativos de munición en PvP (heal, siphon, speed_buff, slow, silence, stun, bleed, poison...)
                    const impactResult = applyAmmoImpactMechanicsToPlayer(victim, attackerAmmoConfig, attacker, io, dmg, state);
                    dmg = impactResult.finalDamage;

                    const hadPvpDmgBeforeCombo = dmg > 0;
                    const comboRes = comboSystem.processAmmoCombos({
                        attacker: attacker,
                        target: victim,
                        isPvP: true,
                        ammoType: attackerAmmoType,
                        currentDamage: dmg,
                        io,
                        state,
                        attackerSocket: socket
                    });
                    if (hadPvpDmgBeforeCombo) {
                        dmg += comboRes.bonusDamage;
                        if (attacker._ultExecuteDmgPct > 0 && victim.maxHp > 0 && (victim.hp / victim.maxHp) < 0.4) {
                            dmg = Math.round(dmg * (1 + attacker._ultExecuteDmgPct / 100));
                        }
                    }
                }
                if (dmg > 0 && victim.vulnerabilityUntil && now < Number(victim.vulnerabilityUntil)) {
                    const vulnMult = Math.max(1, Number(victim.vulnerabilityMult) || 1);
                    if (vulnMult > 1) dmg = Math.max(dmg + 1, Math.round(dmg * vulnMult));
                }
                if (dmg > 0 && victim.ultDmgReductionUntil && victim.ultDmgReductionUntil > Date.now()) {
                    dmg = Math.round(dmg * Math.max(0.2, 1.0 - ((victim.ultDmgReductionPct || 30) / 100)));
                }

                    if (victim.isAsleep && victim.sleepWakeOnDamage !== false) {
                        dmg = dmg * (victim.nightmareMultiplier || 2.0);
                        victim.isAsleep = false;
                        victim.isStunned = false;
                        victim.sleepEndTime = 0;
                        victim.sleepDmgPerSecond = 0;
                        io.to(data.victimId).emit('stunState', { active: false });
                        io.to(data.victimId).emit('gameNotification', { msg: "💥 ¡PESADILLA! Te despertás abruptamente tras recibir daño extra.", type: "warning" });
                    }

                    const splitPvp = computeSplitDamage(victim, dmg);
                    if (victim.shield >= dmg) victim.shield -= dmg;
                    else { victim.hp -= (dmg - victim.shield); victim.shield = 0; }
                    combatTracker.trackDamageDealt(socket.id, data.victimId, Math.round(dmg), 'pvp', state);
                    combatTracker.trackDamageTaken(data.victimId, socket.id, Math.round(dmg), 'pvp', state, {
                        attackerName: attacker.user,
                        attackerKind: 'player',
                        sourceId: isReflect ? 'reflect' : (attackerAmmoType || 'pvp'),
                        sourceName: isReflect ? 'Reflejo de Daño' : (attackerAmmoConfig?.name || null),
                        sourceCategory: isReflect ? 'reflect' : 'ammo',
                        shieldDmg: splitPvp.shieldDmg,
                        hpDmg: splitPvp.hpDmg
                    });
                
                if (victim.hp <= 0) {
                    victim.hp = 0;
                    victim.isDead = true;
                    checkAndProcessDeathDrop(victim, io, state);
                }
                
                recordPlayerCombat(victim, state, now);
                recordPlayerCombat(attacker, state, now);
                victim.lastPvpCombatTime = now;
                attacker.lastPvpCombatTime = now;
                victim.regenDelay = 15000;
                
                io.to(`zone_${victim.zone}`).emit('playerStatSync', { 
                    id: data.victimId, hp: Math.ceil(victim.hp), shield: Math.ceil(victim.shield), 
                    maxHp: victim.maxHp, maxShield: victim.maxShield, isDead: victim.isDead,
                    isInvisible: victim.isInvisible, isInvulnerable: !!victim.isInvulnerable
                });
            } else {
                // v270.25: Forzar sincronización correctiva de la víctima si el PvP está bloqueado/seguro
                // para que el atacante no se quede con la barra de vida desincronizada predictivamente en su pantalla
                io.to(`zone_${victim.zone}`).emit('playerStatSync', { 
                    id: data.victimId, hp: Math.ceil(victim.hp), shield: Math.ceil(victim.shield), 
                    maxHp: victim.maxHp, maxShield: victim.maxShield, isDead: victim.isDead,
                    isInvisible: victim.isInvisible, isInvulnerable: !!victim.isInvulnerable
                });

                if (!attacker.pvpEnabled) {
                    socket.emit('gameNotification', { msg: "PVP BLOQUEADO: Tu modo combate est├í SEGURO", type: "warning" });
                } else if (!victim.pvpEnabled) {
                    socket.emit('gameNotification', { msg: "PVP BLOQUEADO: El objetivo est├í en modo SEGURO", type: "warning" });
                }
            }
        }
    });

    // SISTEMA DE DEFENSA DEL ALTAR: IMPACTO AL ALTAR (Solo uso administrativo; el daño real lo calcula el servidor desde la IA)
    socket.on('altarHit', (hitData) => {
        try {
            const p = state.players[socket.id];
            if (!p || p.isDead || !state.SERVER_CONFIG) return;
            if (!p.isAdmin) {
                Logger.warn('SECURITY', `Evento altarHit bloqueado desde jugador no-admin [${p.user}]`);
                return;
            }

            const altarDefenseConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.gameModes && state.SERVER_CONFIG.gameModes.altar_defense;
            if (!altarDefenseConfig) return;

            const isAltarZone = altarDefenseConfig.maps && altarDefenseConfig.maps.map(Number).includes(Number(p.zone));
            if (!isAltarZone) return;

            // Inicializar el estado del altar en memoria del servidor si es la primera vez
            if (!state.altarState) {
                state.altarState = {
                    hp: Number(altarDefenseConfig.altarHp) || 10000,
                    maxHp: Number(altarDefenseConfig.altarHp) || 10000,
                    shield: Number(altarDefenseConfig.altarShield) || 5000,
                    maxShield: Number(altarDefenseConfig.altarShield) || 5000,
                    zone: p.zone
                };
            }

            let dmg = parseFloat(hitData?.damage) || 0;
            if (!Number.isFinite(dmg) || dmg <= 0) return;

            altarDefenseManager.applyDamageToAltar(dmg, p.zone);
        } catch (e) {
            console.error("Error en altarHit:", e);
        }
    });

}

module.exports = {
    registerCombatHandlers
};
