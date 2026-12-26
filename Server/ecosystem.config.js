// Configuración de producción PM2 para DESCON MMO
// Uso en Oracle Cloud:
//   cd ~/Descon/Server && pm2 startOrReload ecosystem.config.js --update-env && pm2 save
module.exports = {
    apps: [
        {
            name: 'mmo-server',
            script: './server.js',
            cwd: __dirname,
            instances: 1, // Estado del mundo autoritativo en RAM: siempre 1 proceso
            exec_mode: 'fork',
            autorestart: true,
            watch: false,
            max_memory_restart: '1200M',
            // 10s para dar margen al gracefulShutdown (8s) que guarda todos los jugadores en MongoDB
            kill_timeout: 10000,
            listen_timeout: 10000,
            min_uptime: '15s',
            max_restarts: 15,
            restart_delay: 2000,
            merge_logs: true,
            log_date_format: 'YYYY-MM-DD HH:mm:ss',
            error_file: './logs/mmo-server-error.log',
            out_file: './logs/mmo-server-out.log',
            env: {
                NODE_ENV: 'production'
            }
        }
    ]
};
