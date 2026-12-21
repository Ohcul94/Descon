// BossAI.js (Cerebro del Titán v87.10)
const BaseAI = require('./BaseAI');

module.exports = class BossAI extends BaseAI {
    constructor(enemy, config, state) {
        super(enemy, config, state);
        this.currentPhase = 1; // 1: Laser, 2: Ram/Teleport, 3: Missiles
        this.phaseTimer = 0;
        this.nextPhaseTime = Date.now() + 5000;
        this.isRamming = false;
        this.isWaiting = false;
        this.combatStartTime = 0; 
        this.isRage = false;
        this.noAggroStartTime = 0;
        
        this.nextLaserTime = 0;
        this.nextMissileTime = 0;
        this.nextRamTime = 0;
    }

    update(grid, players, now, io) {
        // v266.999: Forzar ciclo base para detectar Agresividad Extrema y Agro Global
        super.update(grid, players, now, io);
        
        // El bicho hereda el target de la lógica base o consulta threatTable
        let target = this.activeTarget || (this.threatTable ? this.threatTable.getTopThreatTarget(players) : null) || this.getNearestPlayer(grid, players);
        if (!target) {
            if (this.noAggroStartTime === 0) this.noAggroStartTime = now;
            
            // v239.02: Reset dinámico según el panel (regenDelayMs) con fallback de 10s
            const resetDelay = this.config.regenDelayMs !== undefined ? Number(this.config.regenDelayMs) : 10000;
            if (now - this.noAggroStartTime > resetDelay) {
                if (this.enemy.hp < this.enemy.maxHp || this.enemy.shield < this.enemy.maxShield) {
                    console.log(`[BOSS-AI] Reset TOTAL (Phase/HP/Clones) para ${this.enemy.name}`);
                    
                    // 1. Reset Stats
                    const oldHp = this.enemy.hp;
                    this.enemy.hp = this.enemy.maxHp;
                    this.enemy.shield = this.enemy.maxShield;

                    io.to(`zone_${this.enemy.zone}`).emit('enemyHealed', { 
                        id: this.enemy.id, 
                        hp: this.enemy.hp, 
                        shield: this.enemy.shield,
                        amount: Math.max(0, this.enemy.hp - oldHp) 
                    });
                    
                    // 2. Reset AI State (Volver a Phase 1)
                    this.isRage = false;
                    this.enemy.isRage = false;
                    this.enemy.lastHit = 0;
                    this.enemy.lastSuccessHit = 0;
                    this.enemy.chaseStartTime = 0;
                    this.enemy.lastHitter = null;
                    this.enemy.currentTarget = null;
                    this.enemy.returningToSpawn = false;
                    this.activeTarget = null;
                    this._inCombat = false;
                    this._inPlayerCombat = false;
                    this.combatStartTime = 0;
                    this.currentPhase = 1;
                    this.isRamming = false;
                    this.isWaiting = false;
                    this.nextPhaseTime = now + 5000;
                    this.nextLaserTime = 0;
                    this.nextMissileTime = 0;
                    this.nextRamTime = 0;
                    
                    // 3. Limpieza de Clones y Proyectiles
                    if (global.serverDespawnClones) global.serverDespawnClones(this.enemy.zone);
                    if (global.serverClearProjectiles) global.serverClearProjectiles(this.enemy.zone, this.enemy.id);
                    if (this.threatTable) this.threatTable.reset();
                }
                this.noAggroStartTime = 0;
            }
            return;
        }
        
        this.noAggroStartTime = 0;
        if (this.combatStartTime === 0) this.combatStartTime = now;

        const angle = Math.atan2(target.y - this.enemy.y, target.x - this.enemy.x);
        this.enemy.rotation = angle + Math.PI / 2; // MIRAR SIEMPRE AL TARGET (v238.95)

        let shouldEnrage = false;
        if (this.config.enrageEnabled) {
            const mode = this.config.enrageMode || 'time';
            const val = Number(this.config.enrageValue || 0);
            if (mode === 'hp' && val > 0) {
                const hpPct = (this.enemy.hp / (this.enemy.maxHp || 1)) * 100;
                if (hpPct <= val) shouldEnrage = true;
            } else if (mode === 'time' && val > 0) {
                if (now - this.combatStartTime > val * 1000) shouldEnrage = true;
            }
        }
        if (!this.isRage && shouldEnrage) {
            this.isRage = true;
            this.enemy.isRage = true;
        }

        const dist = Math.hypot(target.x - this.enemy.x, target.y - this.enemy.y);

        if (this.isRage) {
            this.phaseLasers(target, dist, angle, now, io);
            this.phaseRamTeleport(target, dist, angle, now, io);
            this.phaseHomingMissiles(players, dist, angle, now, io);
            return;
        }

        if (now > this.nextPhaseTime) {
            this.changePhase(now, io);
        }

        if (this.isWaiting) return;

        switch (this.currentPhase) {
            case 1: this.phaseLasers(target, dist, angle, now, io); break;
            case 2: this.phaseRamTeleport(target, dist, angle, now, io); break;
            case 3: this.phaseHomingMissiles(players, dist, angle, now, io); break;
        }
        
        // La regeneración ahora es manejada de forma autoritativa y configurable en BaseAI.update()
    }

    changePhase(now, io) {
        if (!this.isWaiting && !this.isRage) {
            this.isWaiting = true;
            this.nextPhaseTime = now + 2000;
        } else {
            this.isWaiting = false;
            this.currentPhase = (this.currentPhase % 3) + 1;
            this.isRamming = false;
            
            const durations = this.isRage ? { 1: 3000, 2: 2000, 3: 1000 } : { 1: 5000, 2: 3000, 3: 4000 };
            this.nextPhaseTime = now + durations[this.currentPhase];
            
            io.to(`zone_${this.enemy.zone}`).emit('bossPhase', { id: this.enemy.id, phase: this.currentPhase });
        }
    }

    phaseLasers(target, dist, angle, now, io) {
        const laserMech = (this.config.mechanics && Array.isArray(this.config.mechanics))
            ? (this.config.mechanics.find(m => m.type === 'laser') || this.config.mechanics[0])
            : null;
        if (!laserMech) return;

        const cd = Number(laserMech.fireRate || laserMech.cooldown || 1000);
        const bSpeed = Number(laserMech.bulletSpeed || 800);
        const bDmg = Number(laserMech.bulletDamage !== undefined ? laserMech.bulletDamage : (laserMech.damage || 0));

        if (now > (this.nextLaserTime || 0)) {
            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyFire', {
                enemyId: this.enemy.id, targetId: target.socketId || target.id,
                enemyType: this.enemy.type,
                x: this.enemy.x, y: this.enemy.y, angle: angle,
                bulletSpeed: bSpeed,
                damage: this.isRage ? (bDmg * 1.5) : bDmg
            });
            this.nextLaserTime = now + (this.isRage ? Math.round(cd * 0.3) : cd);
        }
        if (!this.isRage) {
            const orbit = angle + Math.PI / 2;
            const speed = this.getSpeed();
            this.enemy.x += Math.cos(orbit) * (speed * 0.5);
            this.enemy.y += Math.sin(orbit) * (speed * 0.5);
        }
    }

    phaseRamTeleport(target, dist, angle, now, io) {
        if (!this.isRamming && now > (this.nextRamTime || 0)) {
            this.isRamming = true;
            this.ramStartTime = now;
        }

        const ramDuration = this.isRage ? 600 : 1000;
        if (this.isRamming) {
            if (now < this.ramStartTime + ramDuration) {
                const speed = this.getSpeed();
                const multiplier = this.isRage ? 5.0 : 3.5;
                this.enemy.x += Math.cos(angle) * (speed * multiplier);
                this.enemy.y += Math.sin(angle) * (speed * multiplier);
            } else {
                const sideAngle = Math.random() * Math.PI * 2;
                this.enemy.x = target.x + Math.cos(sideAngle) * (this.isRage ? 300 : 400);
                this.enemy.y = target.y + Math.sin(sideAngle) * (this.isRage ? 300 : 400);
                this.isRamming = false;
                this.nextRamTime = now + (this.isRage ? 1000 : 3000); 
                if (!this.isRage) this.nextPhaseTime = now; 
            }
        }
    }

    phaseHomingMissiles(players, dist, angle, now, io) {
        const missileMech = (this.config.mechanics && Array.isArray(this.config.mechanics))
            ? (this.config.mechanics.find(m => m.type === 'missile' || m.type === 'ice_missile') || this.config.mechanics.find(m => m.isHoming))
            : null;
        if (!missileMech) return;

        const cd = Number(missileMech.fireRate || missileMech.cooldown || 4000);
        const bSpeed = Number(missileMech.bulletSpeed || 400);
        const bDmg = Number(missileMech.bulletDamage !== undefined ? missileMech.bulletDamage : (missileMech.damage || 0));

        if (now > (this.nextMissileTime || 0)) {
            const nearbyPlayers = Object.values(players || {}).filter(p => 
                String(p.zone) === String(this.enemy.zone) && !p.isDead && p.user && typeof p.x === 'number'
            );
            nearbyPlayers.forEach(p => {
                const pAngle = Math.atan2(p.y - this.enemy.y, p.x - this.enemy.x);
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyFire', {
                    enemyId: this.enemy.id, targetId: p.socketId || p.id,
                    enemyType: this.enemy.type,
                    x: this.enemy.x, y: this.enemy.y, angle: pAngle,
                    type: missileMech.type || 'missile', isHoming: true, life: 240,
                    bulletSpeed: bSpeed,
                    damage: this.isRage ? (bDmg * 2.0) : (bDmg * 1.5)
                });
            });
            this.nextMissileTime = now + (this.isRage ? Math.round(cd * 0.4) : cd); 
        }
    }
};
