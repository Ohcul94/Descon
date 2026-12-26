// Patrones de movimiento de enemigos y jefes (extraído de BaseAI.js)
// Todos los métodos se invocan enlazados a la instancia de BaseAI (BaseAI.prototype).

module.exports = {
    executeActiveMovementLogic(target, dist, angle, now, io) {
        if (this.enemy.isHooking) return;

        // Bloquear movimiento si estamos canalizando
        const hasCastingMech = this.enemy.mechState && Object.values(this.enemy.mechState).some(m => m.isCharging);
        if (hasCastingMech) {
            this.enemy.isMoving = false;
            return;
        }

        const phases = this.config.movementPhases || [];
        const currentPhase = phases[this.enemy._currentPhaseIndex || 0];
        const activeType = currentPhase ? currentPhase.type : (this.config.movementAI || 'chase');

        switch (activeType) {
            case 'chase':
                this._applyChaseMovement(target, dist, angle, now);
                break;
            case 'sniper':
            case 'kiting':
            case 'kite':
                this._applySniperMovement(target, dist, angle, now);
                break;
            case 'orbit':
                this._applyOrbitMovement(target, dist, angle, now);
                break;
            case 'charger':
                this._applyChargerMovement(target, dist, angle, now);
                break;
            case 'zigzag':
                this._applyZigZagMovement(target, dist, angle, now);
                break;
            case 'prowler':
                this._applyProwlerMovement(target, dist, angle, now);
                break;
            case 'kamikaze':
                this._applyKamikazeMovement(target, dist, angle, now);
                break;
            case 'aura_speed':
                this._applyChaseMovement(target, dist, angle, now);
                break;
            case 'altar_rush':
                this._applyAltarRushMovement(target, dist, angle, now);
                break;
            case 'nearest_target':
                this._applyNearestTargetMovement(target, dist, angle, now);
                break;
            case 'boss':
                if (typeof this.applyMovementLogic === 'function') {
                    this.applyMovementLogic(target, dist, angle, now, io);
                } else {
                    this._applyChaseMovement(target, dist, angle, now);
                }
                break;
            default:
                if (typeof this.applyMovementLogic === 'function') {
                    this.applyMovementLogic(target, dist, angle, now, io);
                } else {
                    this._applyChaseMovement(target, dist, angle, now);
                }
                break;
        }
    },

    _applyChaseMovement(target, dist, angle, now) {
        const speed = this.getSpeed();
        const baseStopDist = this.config.stopDist || 80;
        
        if (target && target.id === 'altar') {
            const altarTarget = this._getAltarTarget() || target;
            const altarRadius = Number(altarTarget.radius) || 160;
            const stopDist = Math.max(altarRadius + 30, baseStopDist > 0 ? (altarRadius + baseStopDist) : (altarRadius + 30));
            const dx = this.enemy.x - target.x;
            const dy = this.enemy.y - target.y;
            const distToAltar = Math.hypot(dx, dy);

            if (distToAltar > stopDist) {
                this.enemy.x += Math.cos(angle) * speed;
                this.enemy.y += Math.sin(angle) * speed;
            } else if (distToAltar < stopDist - 20) {
                this.enemy.x -= Math.cos(angle) * (speed * 0.4);
                this.enemy.y -= Math.sin(angle) * (speed * 0.4);
            }
            this.enemy.rotation = angle + Math.PI / 2;
            return;
        }

        const stopDist = baseStopDist;
        if (dist > stopDist) {
            this.enemy.x += Math.cos(angle) * speed;
            this.enemy.y += Math.sin(angle) * speed;
        } else if (dist < stopDist - 20) {
            this.enemy.x -= Math.cos(angle) * (speed * 0.4);
            this.enemy.y -= Math.sin(angle) * (speed * 0.4);
        }
        this.enemy.rotation = angle + Math.PI / 2;

        if (this.enemy.hp < this.enemy.maxHp * 0.15 && now - (this.enemy.lastDash || 0) > 8000) {
            const dashAngle = angle + (Math.PI / 2 + (Math.random() - 0.5));
            this.enemy.x += Math.cos(dashAngle) * 250;
            this.enemy.y += Math.sin(dashAngle) * 250;
            this.enemy.lastDash = now;
        }
    },

    _applySniperMovement(target, dist, angle, now) {
        const speed = this.getSpeed();
        const idealDist = this.config.idealDist || 450;
        
        if (dist > idealDist + 50) {
            this.enemy.x += Math.cos(angle) * speed;
            this.enemy.y += Math.sin(angle) * speed;
        } else if (dist < idealDist - 50) {
            this.enemy.x -= Math.cos(angle) * (speed * 1.2);
            this.enemy.y -= Math.sin(angle) * (speed * 1.2);
        } else {
            const orbitAngle = angle + Math.PI / 2;
            this.enemy.x += Math.cos(orbitAngle) * (speed * 0.5);
            this.enemy.y += Math.sin(orbitAngle) * (speed * 0.5);
        }
        this.enemy.rotation = angle + Math.PI / 2;
    },

    _applyOrbitMovement(target, dist, angle, now) {
        const orbitRadius = this.config.orbitRadius || 250;
        if (this._orbitDir === undefined) {
            this._orbitDir = Math.random() > 0.5 ? 1 : -1;
        }
        const speed = this.getSpeed();

        if (dist > orbitRadius + 50) {
            this.enemy.x += Math.cos(angle) * speed;
            this.enemy.y += Math.sin(angle) * speed;
        } else if (dist < orbitRadius - 50) {
            this.enemy.x -= Math.cos(angle) * speed;
            this.enemy.y -= Math.sin(angle) * speed;
        }

        const orbitAngle = angle + (Math.PI / 2 * this._orbitDir);
        this.enemy.x += Math.cos(orbitAngle) * speed * 0.8;
        this.enemy.y += Math.sin(orbitAngle) * speed * 0.8;

        this.enemy.rotation = angle + Math.PI / 2;

        if (this.enemy.hp < this.enemy.maxHp * 0.25 && now - (this.enemy.lastDash || 0) > 10000) {
            const dashAngle = angle + (Math.PI / 2 + (Math.random() - 0.5));
            this.enemy.x += Math.cos(dashAngle) * 200;
            this.enemy.y += Math.sin(dashAngle) * 200;
            this.enemy.lastDash = now;
        }
    },

    _applyChargerMovement(target, dist, angle, now) {
        const speed = this.getSpeed();
        const chargeCooldown = (this.config.chargeCooldown || 4000) + Math.random() * 2000;

        if (this._chargerIsCharging) {
            const chargeDuration = 600;
            if (now - this._chargerStartTime < chargeDuration) {
                this.enemy.x += Math.cos(this._chargerDirection) * (speed * 4);
                this.enemy.y += Math.sin(this._chargerDirection) * (speed * 4);
                return;
            } else {
                this._chargerIsCharging = false;
                this._chargerLastChargeTime = now;
            }
        }

        if (!this._chargerIsCharging && dist < 500 && now - (this._chargerLastChargeTime || 0) > chargeCooldown) {
            this._chargerIsCharging = true;
            this._chargerStartTime = now;
            this._chargerDirection = angle;
            return;
        }

        if (dist > 30) {
            this.enemy.x += Math.cos(angle) * speed;
            this.enemy.y += Math.sin(angle) * speed;
        }
        this.enemy.rotation = angle + Math.PI / 2;
    },

    _applyZigZagMovement(target, dist, angle, now) {
        const speed = this.getSpeed();
        const stopDist = this.config.stopDist || 150;
        const amplitude = this.config.amplitude !== undefined ? this.config.amplitude : 100;
        const frequency = this.config.frequency !== undefined ? this.config.frequency : 1.5;

        if (dist > stopDist) {
            const dirX = Math.cos(angle);
            const dirY = Math.sin(angle);
            const perpX = -dirY;
            const perpY = dirX;

            const timeSec = now / 1000;
            const phase = 2 * Math.PI * frequency * timeSec;
            const lateralSpeedMult = Math.cos(phase);

            const stepForwardX = dirX * speed;
            const stepForwardY = dirY * speed;

            const stepLateralX = perpX * (amplitude * 2 * Math.PI * frequency) * lateralSpeedMult * 0.033;
            const stepLateralY = perpY * (amplitude * 2 * Math.PI * frequency) * lateralSpeedMult * 0.033;

            this.enemy.x += stepForwardX + stepLateralX;
            this.enemy.y += stepForwardY + stepLateralY;
        } else if (dist < stopDist - 20) {
            this.enemy.x -= Math.cos(angle) * (speed * 0.4);
            this.enemy.y -= Math.sin(angle) * (speed * 0.4);
        }

        this.enemy.rotation = angle + Math.PI / 2;

        if (this.enemy.hp < this.enemy.maxHp * 0.15 && now - (this.enemy.lastDash || 0) > 8000) {
            const dashAngle = angle + (Math.PI / 2 + (Math.random() - 0.5));
            this.enemy.x += Math.cos(dashAngle) * 250;
            this.enemy.y += Math.sin(dashAngle) * 250;
            this.enemy.lastDash = now;
        }
    },

    _applyProwlerMovement(target, dist, angle, now) {
        if (target && target.id !== "altar") {
            this._applyChaseMovement(target, dist, angle, now);
            return;
        }

        const speed = this.getSpeed();
        const patrolRange = this.config.patrolRange !== undefined ? Number(this.config.patrolRange) : 300;
        const changeTrigger = (this.config.changeTrigger === 'time' || this.config.changeTrigger === 'distance') ? this.config.changeTrigger : 'time';
        const changeType = (this.config.changeType === 'random' || this.config.changeType === 'reverse' || this.config.changeType === 'orthogonal') ? this.config.changeType : 'random';
        const changeInterval = this.config.changeInterval !== undefined ? Number(this.config.changeInterval) : 4000;

        if (this._prowlerAngle === undefined) {
            this._prowlerAngle = Math.random() * Math.PI * 2;
            this._prowlerLastChangeTime = now;
            this._prowlerLastChangeX = this.enemy.x;
            this._prowlerLastChangeY = this.enemy.y;
        }

        let shouldChange = false;
        if (changeTrigger === 'time') {
            if (now - this._prowlerLastChangeTime >= changeInterval) {
                shouldChange = true;
            }
        } else if (changeTrigger === 'distance') {
            const traveled = Math.hypot(this.enemy.x - this._prowlerLastChangeX, this.enemy.y - this._prowlerLastChangeY);
            if (traveled >= changeInterval) {
                shouldChange = true;
            }
        }

        const distFromSpawn = Math.hypot(this.enemy.x - this.enemy.startX, this.enemy.y - this.enemy.startY);
        const outOfBounds = distFromSpawn > patrolRange;

        if (shouldChange || outOfBounds) {
            if (outOfBounds) {
                this._prowlerAngle = Math.atan2(this.enemy.startY - this.enemy.y, this.enemy.startX - this.enemy.x);
            } else {
                if (changeType === 'random') {
                    this._prowlerAngle = Math.random() * Math.PI * 2;
                } else if (changeType === 'reverse') {
                    this._prowlerAngle = this._prowlerAngle + Math.PI;
                } else if (changeType === 'orthogonal') {
                    this._prowlerAngle = this._prowlerAngle + (Math.random() > 0.5 ? Math.PI / 2 : -Math.PI / 2);
                } else {
                    this._prowlerAngle = Math.random() * Math.PI * 2;
                }
            }

            while (this._prowlerAngle < -Math.PI) this._prowlerAngle += Math.PI * 2;
            while (this._prowlerAngle > Math.PI) this._prowlerAngle -= Math.PI * 2;

            this._prowlerLastChangeTime = now;
            this._prowlerLastChangeX = this.enemy.x;
            this._prowlerLastChangeY = this.enemy.y;
        }

        const maps = (this.state && this.state.SERVER_CONFIG && this.state.SERVER_CONFIG.mapsConfig) ? this.state.SERVER_CONFIG.mapsConfig : {};
        const mapCfg = maps[this.enemy.zone] || {};
        const minX = (mapCfg.minX !== undefined) ? Number(mapCfg.minX) : 0;
        const minY = (mapCfg.minY !== undefined) ? Number(mapCfg.minY) : 0;
        const mapWidth = Number(mapCfg.width) || 4000;
        const mapHeight = Number(mapCfg.height) || 4000;
        const margin = 80;
        let hitBorder = false;

        let nextX = this.enemy.x + Math.cos(this._prowlerAngle) * speed;
        let nextY = this.enemy.y + Math.sin(this._prowlerAngle) * speed;

        if (nextX <= minX + margin) {
            nextX = minX + margin;
            hitBorder = true;
        } else if (nextX >= minX + mapWidth - margin) {
            nextX = minX + mapWidth - margin;
            hitBorder = true;
        }

        if (nextY <= minY + margin) {
            nextY = minY + margin;
            hitBorder = true;
        } else if (nextY >= minY + mapHeight - margin) {
            nextY = minY + mapHeight - margin;
            hitBorder = true;
        }

        if (hitBorder) {
            const centerX = minX + mapWidth / 2;
            const centerY = minY + mapHeight / 2;
            this._prowlerAngle = Math.atan2(centerY - this.enemy.y, centerX - this.enemy.x);
            while (this._prowlerAngle < -Math.PI) this._prowlerAngle += Math.PI * 2;
            while (this._prowlerAngle > Math.PI) this._prowlerAngle -= Math.PI * 2;

            this._prowlerLastChangeTime = now;
            this._prowlerLastChangeX = this.enemy.x;
            this._prowlerLastChangeY = this.enemy.y;
        }

        this.enemy.x = nextX;
        this.enemy.y = nextY;
        this.enemy.rotation = this._prowlerAngle + Math.PI / 2;
    },

    _applyKamikazeMovement(target, dist, angle, now) {
        this._applyChaseMovement(target, dist, angle, now);
    },

    _applyAltarRushMovement(target, dist, angle, now) {
        let destX = (target && target.id === 'altar') ? target.x : null;
        let destY = (target && target.id === 'altar') ? target.y : null;

        // Si el target no es el altar directamente, buscar las coordenadas del altar
        if (destX === null || destY === null) {
            const altarTarget = this._getAltarTarget();
            if (altarTarget) {
                destX = altarTarget.x;
                destY = altarTarget.y;
            }
        }

        if (destX === null || destY === null) {
            if (target) {
                this._applyChaseMovement(target, dist, angle, now);
            }
            return;
        }

        const dx = destX - this.enemy.x;
        const dy = destY - this.enemy.y;
        const distToAltar = Math.hypot(dx, dy);
        const moveAngle = Math.atan2(dy, dx);
        const speed = this.getSpeed();

        const altarTarget = (target && target.id === 'altar') ? target : this._getAltarTarget();
        const altarRadius = Number(altarTarget?.radius) || 160;
        const configuredStopDist = this.config.stopDist !== undefined ? Number(this.config.stopDist) : 0;
        const stopDist = Math.max(altarRadius + 30, configuredStopDist > 0 ? (altarRadius + configuredStopDist) : (altarRadius + 30));

        if (distToAltar > stopDist) {
            this.enemy.x += Math.cos(moveAngle) * speed;
            this.enemy.y += Math.sin(moveAngle) * speed;
        }
        this.enemy.rotation = moveAngle + Math.PI / 2;
    },

    _applyNearestTargetMovement(target, dist, angle, now) {
        if (!target) {
            // Sin objetivo visible en el rango configurado: detenerse
            this.enemy.isMoving = false;
            return;
        }

        const speed = this.getSpeed();
        const stopDist = this.config.stopDist !== undefined ? Number(this.config.stopDist) : 80;

        if (dist > stopDist) {
            this.enemy.x += Math.cos(angle) * speed;
            this.enemy.y += Math.sin(angle) * speed;
        } else if (dist < Math.max(0, stopDist - 20)) {
            this.enemy.x -= Math.cos(angle) * (speed * 0.4);
            this.enemy.y -= Math.sin(angle) * (speed * 0.4);
        }
        this.enemy.rotation = angle + Math.PI / 2;
    }
};
