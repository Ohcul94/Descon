const DEFAULT_TUTORIAL_STEPS = [
    {
        id: 'welcome',
        title: 'Bienvenida al Sector',
        hidden: false,
        trigger: 'on_login',
        dialogue: '¡Hola, piloto! Soy K.O.B.I., tu asistente orbital. Te voy a explicar paso a paso todos los sistemas de tu nave para que domines la galaxia.',
        emotion: 'happy',
        actionLabel: 'Listo para despegar',
        highlightHud: ''
    },
    {
        id: 'life_and_death',
        title: 'Vida, Escudo y Muerte',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Lo primero que tenés que saber: arriba de tu nave y de tus rivales vas a ver dos barras. La barra azul es el Escudo (absorbe daño primero y se regenera fuera de combate) y la barra verde es la Vida. Si tu barra de Vida llega a 0, morís. De la misma forma, si bajás a 0 la Vida de un enemigo, Jefe o rival, lo derrotás y obtenés recompensas.',
        emotion: 'explain',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'camera_modes',
        title: 'Tipos de Cámaras (O)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Antes de despegar, elegí la vista que más te guste presionando la tecla O para alternar entre 3 modos de cámara: Cámara Fija (centrada en tu nave), Cámara Libre (podés desplazarla por el mapa) y Cámara 3D + Seguimiento. Además podés rotar la vista arrastrando con click izquierdo y hacer zoom con la rueda.',
        emotion: 'explain',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'movement',
        title: 'Propulsores y Navegación',
        hidden: false,
        trigger: 'player_move',
        dialogue: 'Hacé click derecho en cualquier punto del mapa (o usá el joystick táctil en móvil) para pilotar tu nave. Si querés frenar en seco, presioná la tecla S. ¡Completá ambos objetivos!',
        emotion: 'explain',
        actionLabel: 'Mové tu nave',
        highlightHud: '',
        objectives: [
            { trigger: 'player_move', label: 'Mové tu nave (Click derecho en el mapa o joystick)' },
            { trigger: 'player_stop', label: 'Frená en seco presionando la tecla S' }
        ]
    },
    {
        id: 'hud_panels_eye',
        title: 'Mini Íconos y Ojito de Paneles',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En la barra de mini íconos podés abrir tus menús rápido, colapsarla con el botón de flecha para ganar espacio y usar el botón del Ojito (👁️) para activar o desactivar paneles del HUD como el Minimapa, Chat, Escuadrón, Métricas de Combate, FPS/MS y Marco de Objetivo.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'ControlBar'
    },
    {
        id: 'chat_system',
        title: 'Chat y Canales (ENTER)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Para comunicarte con otros pilotos, presioná ENTER para abrir o enviar mensajes en la ventana de Chat. Podés elegir el canal (LOCAL, GLOBAL, EQUIPO o CLAN) desde el selector, y enviar susurros privados escribiendo /w NombreJugador mensaje.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'ChatUI'
    },
    {
        id: 'minimap_sector',
        title: 'Minimapa y Mapa del Sector (TAB)',
        hidden: false,
        trigger: 'open_sector_map',
        dialogue: 'Abajo a la derecha tenés el Minimapa: podés hacer click derecho directo ahí para viajar en autopiloto. Con la tecla TAB abrís el mapa completo del sector actual, donde ves portales, recursos y tu posición. ¡Presioná TAB para verlo!',
        emotion: 'explain',
        actionLabel: 'Abrí el Mapa (TAB)',
        highlightHud: 'RadarWindow'
    },
    {
        id: 'vision_fog',
        title: 'Visión y Niebla de Guerra',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Las zonas oscuras del mapa están cubiertas por Niebla de Guerra. Tu nave tiene un radio de Visión (que podés ampliar con equipamiento, esferas y talentos): todo lo que entra en tu alcance o el de tus aliados despeja la niebla, revela enemigos y queda guardado en tu cuenta.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'RadarWindow'
    },
    {
        id: 'galaxy_warp',
        title: 'Navegación Galáctica (M) y Tipos de Zonas',
        hidden: false,
        trigger: 'open_map',
        dialogue: 'Con la tecla M abrís Navegación Galáctica para ver sectores, nivel recomendado y hacer salto espacial (o cruzar portales con ESPACIO). Tipos de zona:\n• Zona Segura: sin combate, con Crafteo, Baúl y Mercado.\n• Zona Tranquila (PvP Opcional): activás/desactivás combate con Z y NO perdés tus ítems al morir.\n• PvP Obligatorio: combate siempre activo.\n• Pérdida Parcial: al morir perdés el botín de tu Inventario (cae en un cofre), pero conservás tu equipo puesto.\n• Pérdida Total: perdés botín + equipo puesto.\n• INFIERNO: perdés todo y tu nave es destruida.\n¡Abrí el mapa con M!',
        emotion: 'alert',
        actionLabel: 'Abrí Navegación (M)',
        highlightHud: ''
    },
    {
        id: 'ambience',
        title: 'Peligros y Mecánicas de Ambiente',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¡Mantenete alerta al explorar sectores avanzados! Algunos mapas tienen mecánicas de ambiente activas como Radiación (daño continuo), Nebulosa (ralentiza tu nave), Gravedad Alta, Vórtices que succionan, Ceguera, Interferencia o Congelación. Revisá siempre las alertas al entrar.',
        emotion: 'alert',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'combat',
        title: 'Combate y Municiones',
        hidden: false,
        trigger: 'player_fire',
        dialogue: 'Hacé click izquierdo sobre un enemigo para fijarlo como objetivo. Usá A para tu ataque básico, Q / W / E para disparar tus municiones (Láser, Misiles, Minas) o tocá los botones de la barra inferior. ¡Realizá un disparo ahora!',
        emotion: 'alert',
        actionLabel: 'Realizá un disparo',
        highlightHud: 'Skills'
    },
    {
        id: 'skills_passives',
        title: 'Habilidades, Esferas y Pasivas',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En los slots E / R / D / F equipás Esferas de ataque, defensa, utilidad o curación, y en la tecla 1 tu habilidad Definitiva. Además, en Logística (F1) podés cambiar el estilo de tu ataque básico y equipar una Pasiva Única que potencia tu combate.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'Skills'
    },
    {
        id: 'skill_tooltips',
        title: 'Info Rápida de Ataques y Skills',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿No recordás qué hace una habilidad o munición? Dejá el cursor (la manito) durante 2 segundos arriba de cualquier cuadrito de la barra inferior —Ataque Básico (A), Municiones (Q / W), Definitiva (1) o Esferas (E / R / D / F)— y vas a ver un resumen breve con su daño, alcance, enfriamiento y si tu ataque básico tiene una Pasiva equipada.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'Skills'
    },
    {
        id: 'combos',
        title: 'Combos y Sinergias (K)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Al usar tus habilidades en combate acumulás cargas especiales que activan Combos y Sinergias con daño o efectos extra. Presioná la tecla K cuando quieras ver qué combos tenés disponibles y cómo cargarlos.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'status_effects',
        title: 'Estados Alterados (Debuffs y Buffs)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En combate podés recibir o aplicar estados alterados (visibles en Estados Activos):\n• Slow: reduce tu velocidad.\n• Congelación (Freeze): frena drásticamente tu movilidad.\n• Enraizado (Root): no podés moverte, pero sí disparar y usar skills.\n• Aturdimiento (Stun): te incapacita por completo.\n• Silencio: bloquea disparos y habilidades.\n• Sangrado y Veneno: daño continuo por segundo.\n• Miedo (Fear): huís sin control.\n• Provocación: te obliga a atacar al provocador.\n• Polimorfia: transforma tu nave.\n• Vulnerable: recibís más daño.\nTambién existen Buffs positivos como Curación, Turbo, Reflejo, Sigilo e Invulnerabilidad.',
        emotion: 'alert',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'equipment_logistics',
        title: 'Equipamiento (V) y Logística (F1)',
        hidden: false,
        trigger: 'open_inventory',
        dialogue: 'Presioná V para abrir Equipamiento: ahí equipás Armas, Escudos, Motores, Extras, Expansores de Slots y cambiás de Nave. Con F1 abrís Logística para usar la Tienda, Crafteo y Esferas. ¡Abrí ambas ventanas para continuar!',
        emotion: 'explain',
        actionLabel: 'Abrí Equipamiento (V)',
        highlightHud: 'ControlBar',
        objectives: [
            { trigger: 'open_inventory', label: 'Abrí tu Equipamiento (tecla V)' },
            { trigger: 'open_logistics', label: 'Abrí Logística / Tienda / Crafteo (tecla F1)' }
        ]
    },
    {
        id: 'loot_chests',
        title: 'Cofres de Botín y Probabilidades',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Al derrotar enemigos o Jefes pueden soltar un Cofre de Botín según su probabilidad de drop y el multiplicador del sector. ¿Querés ver esa probabilidad? Fijá un enemigo con click izquierdo y presioná la tecla Y para ver su % de Drop de Cofre y recompensas. Para recogerlo, acercate al cofre, presioná ESPACIO (o clic) y reclamá los ítems antes de que expire el cofre y siempre que tengas espacio en el inventario.',
        emotion: 'happy',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'resource_gathering',
        title: 'Sistema de Recolección',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En los mapas vas a encontrar nodos de recursos especiales. Acercate al nodo y presioná ESPACIO (o el botón de acción) para iniciar la canalización de recolección: quedate cerca sin interrumpir el proceso hasta completarlo. Los materiales obtenidos van directo a tu Inventario y sirven para Crafteo y Misiones.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'crafting',
        title: 'Sistema de Crafteo (F1)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Dentro de Logística (tecla F1), en la pestaña Crafteo (habilitada en Zona Segura), podés fabricar armas, escudos, motores, expansores de slots y nuevas naves. Recolectá materiales en los mapas o derrotando enemigos y Jefes para completar tus recetas.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'vault_and_slots',
        title: 'Baúl Seguro y Slots (Inventario/Baúl)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En Zona Segura (Lobby), acercate al Baúl y presioná ESPACIO para abrir tu almacenamiento personal: todo lo guardado en el Baúl queda 100% protegido aunque mueras en zonas con pérdida de botín. Tu Inventario inicia con 30 slots y el Baúl en pestañas de 30 slots; desde el Baúl podés ampliar tu espacio con [+] AÑADIR SLOT (Inventario) o [+] DESBLOQUEAR PESTAÑA (Baúl).',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'marketplace',
        title: 'Mercado Galáctico (Subastas)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En Zona Segura (Lobby), acercate al Mercado y presioná ESPACIO para abrir la Casa de Subastas Galáctica. Podés buscar por categoría y comprar equipo, recursos o munición a otros jugadores usando HUBS u OHCU, o publicar tus propios ítems eligiendo cantidad, moneda y precio (con tasa de publicación e impuesto de venta). Retirá compras y ganancias desde el Buzón del Mercado.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'direct_trade',
        title: 'Comercio Directo entre Pilotos',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿Querés intercambiar ítems cara a cara con otro jugador? Acercate a su nave en el mismo sector (a menos de 500 px) y usá cualquiera de estas dos formas:\n1) Presioná ESC → INVITAR A COMERCIAR (CLIC) y hacé click izquierdo sobre el piloto iluminado (o click derecho para cancelar).\n2) O escribí /trade NombrePiloto en el chat.\nCuando acepte, ambos ponen ítems en la mesa y el intercambio solo se completa cuando los dos presionan Confirmar.',
        emotion: 'happy',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'stats_character',
        title: 'Estadísticas del Piloto (C)',
        hidden: false,
        trigger: 'open_stats',
        dialogue: 'Presionando la tecla C abrís Estadísticas del Piloto: ahí podés revisar en vivo tu Vida, Escudo, Regeneración, Daño, Probabilidad y Daño Crítico, Velocidad, Visión y todas las mejoras sumadas de tu equipo y talentos. ¡Abrilo con C!',
        emotion: 'explain',
        actionLabel: 'Abrí Estadísticas (C)',
        highlightHud: ''
    },
    {
        id: 'progression',
        title: 'Formas de Progresión',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿Cómo te hacés más fuerte en Descon? Tenés varias vías de progresión:\n1. Experiencia y Niveles: matá enemigos/Jefes y completá misiones para subir de nivel.\n2. Equipamiento (V) y Crafteo (F1): mejorá Armas, Escudos, Motores, Expansores de Slots y conseguí mejores Naves.\n3. Esferas, Definitiva y Pasiva Única (F1).\n4. Árbol de Talentos (T): mejoras permanentes.\n5. Misiones (L) y Pase de Batalla (F4): ganá HUBS, OHCU, ítems y desbloqueos.',
        emotion: 'happy',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'currencies',
        title: 'Monedas del Universo: HUBS y OHCU',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En Descon existen dos monedas principales (si pasás el cursor sobre su ícono ves cuál es):\n• 🟡 HUBS: moneda base para munición, compras iniciales en Tienda (F1), crafteo, saltos espaciales (M) y comercio.\n• 💎 OHCU: moneda avanzada para naves, equipamiento superior, esferas, expansores y subastas.\n¿Cómo conseguirlas? Derrotando enemigos y Jefes, completando Misiones (L), avanzando en el Pase de Batalla (F4), participando en Eventos/Modos (Extracción, Altar, Arenas, Rankings) o vendiendo ítems en el Mercado.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'talents_quests',
        title: 'Talentos (T) y Misiones (L)',
        hidden: false,
        trigger: 'open_talents',
        dialogue: 'Cada vez que subís de nivel ganás puntos para el Árbol de Talentos (tecla T), dividido en Ingeniería, Combate y Ciencia (vida, daño, velocidad, visión y más). Y con la tecla L abrís tus Misiones para ganar recompensas y desbloqueos.',
        emotion: 'explain',
        actionLabel: 'Abrí Talentos y Misiones',
        highlightHud: '',
        objectives: [
            { trigger: 'open_talents', label: 'Abrí el Árbol de Talentos (tecla T)' },
            { trigger: 'open_quests', label: 'Abrí tu Diario de Misiones (tecla L)' }
        ]
    },
    {
        id: 'inspect',
        title: 'Inspeccionar Objetivos (Y)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿Querés conocer los datos de otro piloto, un enemigo o un Jefe? Fijalo haciendo click izquierdo encima y presioná la tecla Y para abrir Inspeccionar: ahí podés ver su vida, escudo, equipamiento, habilidades, ataque básico y su pasiva activa.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'party',
        title: 'Escuadrón / Party (P)',
        hidden: false,
        trigger: 'open_party',
        dialogue: 'Volar en Escuadrón te permite cazar en grupo. Presioná la tecla P para abrir el menú de Escuadrón (o escribí /party NombrePiloto en el chat): podés crear un grupo, invitar pilotos cercanos, ver su estado en vivo en el HUD y coordinar objetivos. ¡Abrí Escuadrón con P!',
        emotion: 'happy',
        actionLabel: 'Abrí Escuadrón (P)',
        highlightHud: 'PartyHUD'
    },
    {
        id: 'clan',
        title: 'Clan y Flota (G)',
        hidden: false,
        trigger: 'open_clan',
        dialogue: 'Si buscás una comunidad estable, presioná la tecla G para abrir el panel de Clan: podés fundar tu propio Clan o solicitar ingreso a uno existente, gestionar rangos de flota, ver miembros conectados y usar el chat de Clan. ¡Abrí Clan con G!',
        emotion: 'happy',
        actionLabel: 'Abrí Clan (G)',
        highlightHud: ''
    },
    {
        id: 'settings_and_performance',
        title: 'Configuraciones, Bindeo y Rendimiento',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¡Último paso! Presionando ESC → Configuraciones podés personalizar TODO: bindear/reasignar todas las teclas a tu gusto (y botones del mouse), ajustar la Calidad Gráfica (Baja/Media/Alta, Escala 3D, FPS, estrellas, efectos del cielo, nombres/barras y HUD) y la Calidad Sonora (volumen independiente de Música y SFX).{PLATFORM_SETTINGS_GUIDE}\n\nPodés repasar esta guía cuando quieras desde ESC → Guía / Tutorial. ¡Buen vuelo, piloto!',
        emotion: 'celebrate',
        actionLabel: 'Finalizar Guía',
        highlightHud: ''
    }
];

const getDefaultTutorialConfig = () => ({
    enabled: true,
    companionName: 'K.O.B.I.',
    companionTitle: 'Asistente Táctico Orbital',
    companionGlb: '',
    companionScale: 1.0,
    companionRotY: 0,
    companionOffsetY: 0.0,
    skipDelaySeconds: 2.0,
    showOnFirstLogin: true,
    allowReplayFromMenu: true,
    steps: JSON.parse(JSON.stringify(DEFAULT_TUTORIAL_STEPS))
});

module.exports = {
    DEFAULT_TUTORIAL_STEPS,
    getDefaultTutorialConfig
};
