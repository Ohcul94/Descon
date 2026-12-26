const Logger = require('./logger');

const registerProcessLifecycle = ({ io, mongoose, players, savePlayerToDB, getConfigWriteQueue }) => {
    process.on('unhandledRejection', (reason) => {
        Logger.error('PROCESS', `Unhandled Promise Rejection: ${reason && reason.stack ? reason.stack : reason}`);
    });

    process.on('uncaughtException', (err) => {
        Logger.error('PROCESS', `Uncaught Exception: ${err && err.stack ? err.stack : err}`);
    });

    let isShuttingDown = false;
    async function gracefulShutdown(signal) {
        if (isShuttingDown) return;
        isShuttingDown = true;
        Logger.warn('SHUTDOWN', `Recibida señal ${signal}. Guardando jugadores en MongoDB antes de salir...`);

        const forceTimer = setTimeout(() => {
            Logger.error('SHUTDOWN', 'Timeout de apagado limpio (8s). Forzando salida.');
            process.exit(1);
        }, 8000);
        if (typeof forceTimer.unref === 'function') forceTimer.unref();

        try {
            const sids = Object.keys(players);
            await Promise.allSettled(sids.map(sid => savePlayerToDB(sid)));
            const writeQueue = typeof getConfigWriteQueue === 'function' ? getConfigWriteQueue() : null;
            if (writeQueue && typeof writeQueue.catch === 'function') {
                await writeQueue.catch(() => {});
            }
            Logger.success('SHUTDOWN', `${sids.length} jugador(es) guardados correctamente.`);
        } catch (e) {
            Logger.error('SHUTDOWN', `Error guardando estado en apagado: ${e.message}`);
        }

        try { io.close(); } catch {}
        try { await mongoose.connection.close(); } catch {}
        clearTimeout(forceTimer);
        process.exit(0);
    }

    process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
    process.on('SIGINT', () => gracefulShutdown('SIGINT'));

    return { gracefulShutdown };
};

module.exports = { registerProcessLifecycle };
