-- ======================================================================
-- Script: esquema_sistema_comunicativo_ceb.sql
-- Objetivo: Crear BD, tablas (3FN), constraints e inserts de prueba.
-- Entorno: MariaDB 10.4.32 (XAMPP) - Charset español y TZ -05:00.
-- ======================================================================

-- Configura la zona horaria de la sesión a -05:00 (Colombia, etc.).
SET time_zone = '-05:00';

-- Usa un modo SQL seguro para buenas prácticas (evita valores implícitos).
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION';

-- Crea la base de datos solo si no existe, con utf8mb4 y colación española.
CREATE DATABASE IF NOT EXISTS ceb_comunicativo
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_spanish_ci;

-- Selecciona la base de datos para el resto de operaciones.
USE ceb_comunicativo;

-- ======================================================================
-- Tabla: roles (catálogo de roles del sistema)
-- RF 1.4 Asignación de roles. SRS: roles admin/docente/padre/estudiante.
-- Relación: 1 (rol) a N (usuarios).
-- ======================================================================
CREATE TABLE IF NOT EXISTS roles (
  id_rol              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  nombre              VARCHAR(50)      NOT NULL,               -- Nombre del rol
  descripcion         VARCHAR(200)     NULL,                   -- Descripción opcional
  activo              TINYINT(1)       NOT NULL DEFAULT 1,     -- Flag de estado
  creado_en           TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_roles PRIMARY KEY (id_rol),                    -- PK
  CONSTRAINT uq_roles_nombre UNIQUE (nombre),                  -- Unicidad por nombre
  CONSTRAINT chk_roles_activo CHECK (activo IN (0,1))          -- Valida 0/1
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Catálogo de roles del sistema (1:N con usuarios).';

-- Índice secundario útil para búsquedas por estado.
CREATE INDEX ix_roles_activo ON roles (activo);

-- ======================================================================
-- Tabla: usuarios
-- RF 1.1 Registro; RF 1.2 Inicio de sesión; RF 1.3 Perfiles.
-- Relación: N (usuarios) a 1 (rol). Comentario explica 1:N.
-- ======================================================================
CREATE TABLE IF NOT EXISTS usuarios (
  id_usuario          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  id_rol              BIGINT UNSIGNED NOT NULL,                 -- FK a roles (1:N)
  tipo_documento      ENUM('CC','TI','CE','PP','NIT') NOT NULL, -- Tipo doc
  numero_documento    VARCHAR(30)      NOT NULL,                -- Número doc
  nombres             VARCHAR(80)      NOT NULL,                -- Nombres
  apellidos           VARCHAR(80)      NOT NULL,                -- Apellidos
  email               VARCHAR(120)     NOT NULL,                -- Correo (único)
  telefono            VARCHAR(20)      NULL,                    -- Tel opcional
  hash_password       CHAR(60)         NOT NULL,                -- Hash (BCrypt/Argon)
  estado              ENUM('ACTIVO','BLOQUEADO','INACTIVO') NOT NULL DEFAULT 'ACTIVO', -- Estado
  ultimo_acceso       DATETIME         NULL,                    -- Último login
  creado_en           TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_usuarios PRIMARY KEY (id_usuario),              -- PK
  CONSTRAINT fk_usuarios_roles FOREIGN KEY (id_rol)             -- FK (1 rol : N usuarios)
    REFERENCES roles (id_rol)
    ON DELETE RESTRICT                                          -- No borrar en cascada
    ON UPDATE CASCADE,                                          -- Actualiza id de rol si cambia
  CONSTRAINT uq_usuarios_email UNIQUE (email),                   -- Email único
  CONSTRAINT uq_usuarios_documento UNIQUE (tipo_documento, numero_documento), -- Doc único
  CONSTRAINT chk_usuarios_estado CHECK (estado IN ('ACTIVO','BLOQUEADO','INACTIVO')) -- Valida estado
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Usuarios del sistema (N:1 con roles).';

-- Índices para rendimiento en búsquedas por rol y estado.
CREATE INDEX ix_usuarios_id_rol ON usuarios (id_rol);
CREATE INDEX ix_usuarios_estado ON usuarios (estado);

-- ======================================================================
-- Tabla: grupos (segmentos/colecciones de usuarios, p. ej., “Curso 6A”)
-- Soporta RF 2.1 segmentación de anuncios “padres de un curso específico”.
-- Relación: N:M con usuarios vía miembros_grupo.
-- ======================================================================
CREATE TABLE IF NOT EXISTS grupos (
  id_grupo            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  nombre              VARCHAR(100)     NOT NULL,                -- Nombre del grupo
  descripcion         VARCHAR(200)     NULL,                    -- Descripción
  activo              TINYINT(1)       NOT NULL DEFAULT 1,      -- Activo/inactivo
  creado_en           TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_grupos PRIMARY KEY (id_grupo),                  -- PK
  CONSTRAINT uq_grupos_nombre UNIQUE (nombre),                  -- Nombre único
  CONSTRAINT chk_grupos_activo CHECK (activo IN (0,1))          -- Valida 0/1
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Grupos/segmentos para dirigir contenidos (N:M con usuarios).';

-- ======================================================================
-- Tabla: miembros_grupo (resuelve N:M entre usuarios y grupos)
-- ======================================================================
CREATE TABLE IF NOT EXISTS miembros_grupo (
  id_miembro_grupo    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  id_grupo            BIGINT UNSIGNED NOT NULL,                 -- FK a grupos
  id_usuario          BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  creado_en           TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_miembros_grupo PRIMARY KEY (id_miembro_grupo),  -- PK
  CONSTRAINT uq_miembros_grupo UNIQUE (id_grupo, id_usuario),   -- Evita duplicados
  CONSTRAINT fk_miembros_grupo_grupos FOREIGN KEY (id_grupo)    -- FK a grupos
    REFERENCES grupos (id_grupo)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_miembros_grupo_usuarios FOREIGN KEY (id_usuario) -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Miembros de grupos (N:M usuarios↔grupos).';

-- Índices para joins frecuentes.
CREATE INDEX ix_mg_grupo ON miembros_grupo (id_grupo);
CREATE INDEX ix_mg_usuario ON miembros_grupo (id_usuario);

-- ======================================================================
-- Tabla: noticias (anuncios/publicaciones)
-- RF 2.1: creación/edición/publicación por admin/docentes; segmentación.
-- Relación: N (noticias) a 1 (usuarios.autor).
-- ======================================================================
CREATE TABLE IF NOT EXISTS noticias (
  id_noticia          BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT, -- PK única
  titulo              VARCHAR(200)     NOT NULL,                -- Título
  contenido           MEDIUMTEXT       NOT NULL,                -- Cuerpo
  estado              ENUM('BORRADOR','PUBLICADA','ARCHIVADA') NOT NULL DEFAULT 'BORRADOR', -- Estado
  fecha_publicacion   DATETIME         NULL,                    -- Fecha publicación
  autor_id            BIGINT UNSIGNED  NOT NULL,                -- FK a usuarios (autor)
  creado_en           TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_noticias PRIMARY KEY (id_noticia),              -- PK
  CONSTRAINT fk_noticias_autor FOREIGN KEY (autor_id)           -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_noticias_estado CHECK (estado IN ('BORRADOR','PUBLICADA','ARCHIVADA')) -- Valida estado
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Noticias/Anuncios (N:1 con usuarios como autor).';

-- Índices para búsquedas por estado y fecha.
CREATE INDEX ix_noticias_estado ON noticias (estado);
CREATE INDEX ix_noticias_fecha ON noticias (fecha_publicacion);

-- ======================================================================
-- Tabla: noticias_destinatarios (segmentación N:M por grupos o roles)
-- Permite dirigir una noticia a 1..N grupos y/o a 1..N roles.
-- ======================================================================
CREATE TABLE IF NOT EXISTS noticias_destinatarios (
  id_noticia_dest     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  id_noticia          BIGINT UNSIGNED NOT NULL,                 -- FK a noticias
  id_grupo            BIGINT UNSIGNED NULL,                     -- FK opcional a grupos
  id_rol              BIGINT UNSIGNED NULL,                     -- FK opcional a roles
  CONSTRAINT pk_noticias_dest PRIMARY KEY (id_noticia_dest),    -- PK
  CONSTRAINT fk_nd_noticia FOREIGN KEY (id_noticia)             -- FK a noticias
    REFERENCES noticias (id_noticia)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_nd_grupo FOREIGN KEY (id_grupo)                 -- FK opcional a grupos
    REFERENCES grupos (id_grupo)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT fk_nd_rol FOREIGN KEY (id_rol)                     -- FK opcional a roles
    REFERENCES roles (id_rol)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT chk_nd_destino CHECK (id_grupo IS NOT NULL OR id_rol IS NOT NULL) -- Exige al menos un destino
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Destinos de noticia por grupo y/o rol (N:M).';

-- Índices por destino para consultas rápidas.
CREATE INDEX ix_nd_grupo ON noticias_destinatarios (id_grupo);
CREATE INDEX ix_nd_rol ON noticias_destinatarios (id_rol);

-- ======================================================================
-- Tabla: calendario_eventos
-- RF 2.2 Gestión y visualización del calendario escolar.
-- ======================================================================
CREATE TABLE IF NOT EXISTS calendario_eventos (
  id_evento           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  titulo              VARCHAR(200)    NOT NULL,                 -- Título del evento
  descripcion         TEXT            NULL,                     -- Descripción
  fecha_inicio        DATETIME        NOT NULL,                 -- Inicio
  fecha_fin           DATETIME        NOT NULL,                 -- Fin
  tipo                ENUM('ACADÉMICO','CULTURAL','DEPORTIVO','OTRO') NOT NULL DEFAULT 'OTRO', -- Tipo
  ubicacion           VARCHAR(150)    NULL,                     -- Ubicación
  es_publico          TINYINT(1)      NOT NULL DEFAULT 1,       -- Visibilidad
  creado_por          BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  creado_en           TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_calendario_eventos PRIMARY KEY (id_evento),     -- PK
  CONSTRAINT fk_evento_usuario FOREIGN KEY (creado_por)         -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_evento_publico CHECK (es_publico IN (0,1)),    -- Valida 0/1
  CONSTRAINT chk_evento_fechas CHECK (fecha_fin >= fecha_inicio) -- Valida rango
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Eventos del calendario escolar.';

-- Índices por rango de fechas y tipo para vistas de agenda.
CREATE INDEX ix_eventos_fechas ON calendario_eventos (fecha_inicio, fecha_fin);
CREATE INDEX ix_eventos_tipo ON calendario_eventos (tipo);

-- ======================================================================
-- Tabla: documentos
-- RF 2.3: carga/gestión de documentos accesibles por roles/grupos.
-- ======================================================================
CREATE TABLE IF NOT EXISTS documentos (
  id_documento        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  titulo              VARCHAR(200)    NOT NULL,                 -- Título
  descripcion         TEXT            NULL,                     -- Descripción
  ruta_almacenamiento VARCHAR(255)    NOT NULL,                 -- Ruta en disco/URL interna
  tipo_mime           VARCHAR(100)    NOT NULL,                 -- MIME type
  tamanio_bytes       BIGINT UNSIGNED NOT NULL,                 -- Tamaño
  visibilidad         ENUM('PÚBLICO','PRIVADO') NOT NULL DEFAULT 'PRIVADO', -- Visibilidad
  checksum_sha256     CHAR(64)        NOT NULL,                 -- Integridad
  subido_por          BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  fecha_subida        DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Fecha subida
  creado_en           TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_documentos PRIMARY KEY (id_documento),          -- PK
  CONSTRAINT fk_documentos_usuario FOREIGN KEY (subido_por)     -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT uq_documentos_checksum UNIQUE (checksum_sha256)    -- Evita duplicados
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Documentos publicados (normativas, formularios, etc.).';

-- Índices por visibilidad y subida para listados eficientes.
CREATE INDEX ix_documentos_visibilidad ON documentos (visibilidad);
CREATE INDEX ix_documentos_fecha ON documentos (fecha_subida);

-- ======================================================================
-- Tabla: mensajes (cabecera de conversación punto-a-punto)
-- RF 3.1: mensajería interna entre usuarios.
-- Relación: 1 (mensaje) a N (destinatarios) en mensajes_destinatarios.
-- ======================================================================
CREATE TABLE IF NOT EXISTS mensajes (
  id_mensaje          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  remitente_id        BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  asunto              VARCHAR(200)    NOT NULL,                 -- Asunto
  cuerpo              MEDIUMTEXT      NOT NULL,                 -- Contenido
  fecha_envio         DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Fecha
  estado              ENUM('ENVIADO','BORRADO') NOT NULL DEFAULT 'ENVIADO', -- Estado lógico
  creado_en           TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Audit
  actualizado_en      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Audit
  CONSTRAINT pk_mensajes PRIMARY KEY (id_mensaje),              -- PK
  CONSTRAINT fk_mensajes_remitente FOREIGN KEY (remitente_id)   -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Mensajes internos (1:N con destinatarios).';

-- Índices por remitente y fecha para bandejas.
CREATE INDEX ix_mensajes_remitente ON mensajes (remitente_id);
CREATE INDEX ix_mensajes_fecha ON mensajes (fecha_envio);

-- ======================================================================
-- Tabla: mensajes_destinatarios (N:M mensajes ↔ usuarios)
-- Permite múltiples destinatarios y estado de lectura por usuario.
-- ======================================================================
CREATE TABLE IF NOT EXISTS mensajes_destinatarios (
  id_mensaje_dest     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  id_mensaje          BIGINT UNSIGNED NOT NULL,                 -- FK a mensajes
  destinatario_id     BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  leido_en            DATETIME        NULL,                     -- Timestamp lectura
  eliminado           TINYINT(1)      NOT NULL DEFAULT 0,       -- Borrado lógico
  CONSTRAINT pk_mensajes_dest PRIMARY KEY (id_mensaje_dest),    -- PK
  CONSTRAINT uq_mensajes_dest UNIQUE (id_mensaje, destinatario_id), -- Evita duplicados
  CONSTRAINT fk_md_mensaje FOREIGN KEY (id_mensaje)             -- FK a mensajes
    REFERENCES mensajes (id_mensaje)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_md_destinatario FOREIGN KEY (destinatario_id)   -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_md_eliminado CHECK (eliminado IN (0,1))        -- Valida 0/1
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Destinatarios de mensajes (N:M con estado por usuario).';

-- Índices para bandejas del destinatario.
CREATE INDEX ix_md_destinatario ON mensajes_destinatarios (destinatario_id, leido_en);

-- ======================================================================
-- Tabla: notificaciones (push/alertas por usuario)
-- RF 3.2: notificaciones automáticas a usuarios móviles.
-- ======================================================================
CREATE TABLE IF NOT EXISTS notificaciones (
  id_notificacion     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  usuario_id          BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  tipo                VARCHAR(50)     NOT NULL,                 -- Tipo (ej. 'NUEVA_NOTICIA')
  titulo              VARCHAR(150)    NOT NULL,                 -- Título
  cuerpo              VARCHAR(300)    NOT NULL,                 -- Mensaje corto
  url_destino         VARCHAR(255)    NULL,                     -- Link opcional
  leido               TINYINT(1)      NOT NULL DEFAULT 0,       -- Leída/no
  enviado_en          DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Fecha envío
  CONSTRAINT pk_notificaciones PRIMARY KEY (id_notificacion),   -- PK
  CONSTRAINT fk_notif_usuario FOREIGN KEY (usuario_id)          -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_notif_leido CHECK (leido IN (0,1))             -- Valida 0/1
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Notificaciones por usuario.';

-- Índices para bandeja de notificaciones del usuario.
CREATE INDEX ix_notif_usuario ON notificaciones (usuario_id, leido);

-- ======================================================================
-- Tabla: sesiones_autenticacion (bitácora de logins)
-- RNF 2.2: seguridad de autenticación; auditoría de accesos.
-- ======================================================================
CREATE TABLE IF NOT EXISTS sesiones_autenticacion (
  id_sesion           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  usuario_id          BIGINT UNSIGNED NOT NULL,                 -- FK a usuarios
  ip_origen           VARCHAR(45)     NOT NULL,                 -- IPv4/IPv6
  user_agent          VARCHAR(255)    NOT NULL,                 -- Agente
  exitoso             TINYINT(1)      NOT NULL,                 -- 1 ok / 0 fallo
  creado_en           DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Momento
  CONSTRAINT pk_sesiones PRIMARY KEY (id_sesion),               -- PK
  CONSTRAINT fk_sesiones_usuario FOREIGN KEY (usuario_id)       -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_sesion_exitoso CHECK (exitoso IN (0,1))        -- Valida 0/1
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Bitácora de autenticación.';

-- Índices por usuario y éxito para análisis de seguridad.
CREATE INDEX ix_sesiones_usuario ON sesiones_autenticacion (usuario_id, creado_en);
CREATE INDEX ix_sesiones_exitoso ON sesiones_autenticacion (exitoso);

-- ======================================================================
-- Tabla: auditoria (registro de acciones en el sistema)
-- RNF 2.1/4.1: protección de datos, trazabilidad y mantenibilidad.
-- ======================================================================
CREATE TABLE IF NOT EXISTS auditoria (
  id_auditoria        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, -- PK única
  usuario_id          BIGINT UNSIGNED NULL,                     -- FK a usuarios (puede ser NULL)
  accion              VARCHAR(60)     NOT NULL,                 -- Acción (ej. 'CREAR_NOTICIA')
  entidad             VARCHAR(60)     NOT NULL,                 -- Entidad afectada
  entidad_id          BIGINT UNSIGNED NULL,                     -- ID de la entidad
  detalles            JSON            NULL,                     -- Datos adicionales
  creado_en           DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Momento
  CONSTRAINT pk_auditoria PRIMARY KEY (id_auditoria),           -- PK
  CONSTRAINT fk_auditoria_usuario FOREIGN KEY (usuario_id)      -- FK a usuarios
    REFERENCES usuarios (id_usuario)
    ON DELETE SET NULL
    ON UPDATE CASCADE
) ENGINE=InnoDB
  DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_spanish_ci
  COMMENT='Auditoría de acciones y cambios.';

-- Índices por entidad y fecha para trazabilidad eficiente.
CREATE INDEX ix_audit_entidad ON auditoria (entidad, entidad_id);
CREATE INDEX ix_audit_fecha ON auditoria (creado_en);

-- ======================================================================
-- DATOS FICTICIOS (verificación del funcionamiento)
-- Inserta roles base.
-- ======================================================================
INSERT INTO roles (nombre, descripcion, activo)
VALUES
  ('ADMINISTRADOR', 'Acceso total y gestión del sistema', 1),
  ('DOCENTE',        'Gestiona clases, noticias y eventos', 1),
  ('PADRE',          'Acceso a información de sus hijos', 1),
  ('ESTUDIANTE',     'Consulta noticias, eventos y mensajes', 1)
ON DUPLICATE KEY UPDATE descripcion = VALUES(descripcion);

-- Inserta usuarios de ejemplo con contraseñas hash (simuladas).
INSERT INTO usuarios
  (id_rol, tipo_documento, numero_documento, nombres, apellidos, email, telefono, hash_password, estado, ultimo_acceso)
VALUES
  ((SELECT id_rol FROM roles WHERE nombre='ADMINISTRADOR'), 'CC','10000001','Andrés Camilo','Santa Tique','admin@ceb.edu','300000001','%$argon2id$hash_simulado%', 'ACTIVO', NULL),
  ((SELECT id_rol FROM roles WHERE nombre='DOCENTE'),        'CC','10000002','Nixon Aneider','Rubio Cruz','nixon@ceb.edu','300000002','%$argon2id$hash_simulado%', 'ACTIVO', NULL),
  ((SELECT id_rol FROM roles WHERE nombre='PADRE'),          'CC','10000003','Kevin','Paez Masmela','kevin.padre@ceb.edu','300000003','%$argon2id$hash_simulado%', 'ACTIVO', NULL),
  ((SELECT id_rol FROM roles WHERE nombre='ESTUDIANTE'),     'TI','10000004','Isaac Michell','Estarita González','isaac@ceb.edu','300000004','%$argon2id$hash_simulado%', 'ACTIVO', NULL);

-- Inserta grupos (segmentos) de ejemplo.
INSERT INTO grupos (nombre, descripcion, activo)
VALUES
  ('Curso 6A', 'Estudiantes y padres del curso 6A', 1),
  ('Curso 7B', 'Estudiantes y padres del curso 7B', 1)
ON DUPLICATE KEY UPDATE descripcion = VALUES(descripcion);

-- Asigna miembros a grupos.
INSERT INTO miembros_grupo (id_grupo, id_usuario)
VALUES
  ((SELECT id_grupo FROM grupos WHERE nombre='Curso 6A'),
   (SELECT id_usuario FROM usuarios WHERE email='isaac@ceb.edu')),
  ((SELECT id_grupo FROM grupos WHERE nombre='Curso 6A'),
   (SELECT id_usuario FROM usuarios WHERE email='kevin.padre@ceb.edu'));

-- Inserta una noticia de ejemplo (publicada).
INSERT INTO noticias (titulo, contenido, estado, fecha_publicacion, autor_id)
VALUES
  ('Semana Cultural 2025',
   'Se invita a toda la comunidad a participar en actividades culturales.',
   'PUBLICADA',
   NOW(),
   (SELECT id_usuario FROM usuarios WHERE email='nixon@ceb.edu'));

-- Segmenta la noticia al grupo Curso 6A y al rol ESTUDIANTE.
INSERT INTO noticias_destinatarios (id_noticia, id_grupo, id_rol)
VALUES
  ((SELECT id_noticia FROM noticias WHERE titulo='Semana Cultural 2025'),
   (SELECT id_grupo FROM grupos WHERE nombre='Curso 6A'),
   NULL),
  ((SELECT id_noticia FROM noticias WHERE titulo='Semana Cultural 2025'),
   NULL,
   (SELECT id_rol FROM roles WHERE nombre='ESTUDIANTE'));

-- Inserta eventos de calendario.
INSERT INTO calendario_eventos
  (titulo, descripcion, fecha_inicio, fecha_fin, tipo, ubicacion, es_publico, creado_por)
VALUES
  ('Inicio de clases', 'Apertura del periodo académico', '2025-01-27 07:00:00', '2025-01-27 12:00:00', 'ACADÉMICO', 'Sede principal', 1,
   (SELECT id_usuario FROM usuarios WHERE email='admin@ceb.edu')),
  ('Intercolegiados', 'Jornadas deportivas', '2025-03-10 08:00:00', '2025-03-12 17:00:00', 'DEPORTIVO', 'Polideportivo', 1,
   (SELECT id_usuario FROM usuarios WHERE email='nixon@ceb.edu'));

-- Inserta documentos de ejemplo.
INSERT INTO documentos
  (titulo, descripcion, ruta_almacenamiento, tipo_mime, tamanio_bytes, visibilidad, checksum_sha256, subido_por)
VALUES
  ('Manual de Convivencia', 'Normativas institucionales',
   '/docs/manual_convivencia.pdf', 'application/pdf', 524288, 'PÚBLICO',
   'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
   (SELECT id_usuario FROM usuarios WHERE email='admin@ceb.edu')),
  ('Formulario de Inscripción', 'Para nuevos estudiantes',
   '/docs/form_inscripcion.pdf', 'application/pdf', 262144, 'PÚBLICO',
   'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
   (SELECT id_usuario FROM usuarios WHERE email='admin@ceb.edu'));

-- Inserta un mensaje con dos destinatarios.
INSERT INTO mensajes (remitente_id, asunto, cuerpo)
VALUES
  ((SELECT id_usuario FROM usuarios WHERE email='nixon@ceb.edu'),
   'Reunión de padres',
   'Estimados, la reunión será el viernes 10:00 a.m. en el auditorio.');

-- Agrega destinatarios (padre y estudiante).
INSERT INTO mensajes_destinatarios (id_mensaje, destinatario_id)
VALUES
  ((SELECT id_mensaje FROM mensajes ORDER BY id_mensaje DESC LIMIT 1),
   (SELECT id_usuario FROM usuarios WHERE email='kevin.padre@ceb.edu')),
  ((SELECT id_mensaje FROM mensajes ORDER BY id_mensaje DESC LIMIT 1),
   (SELECT id_usuario FROM usuarios WHERE email='isaac@ceb.edu'));

-- Inserta notificaciones a los usuarios destinatarios.
INSERT INTO notificaciones (usuario_id, tipo, titulo, cuerpo, url_destino)
VALUES
  ((SELECT id_usuario FROM usuarios WHERE email='kevin.padre@ceb.edu'),
   'NUEVO_MENSAJE', 'Nuevo mensaje recibido', 'Tiene un nuevo mensaje interno.',
   '/app/mensajes/'),
  ((SELECT id_usuario FROM usuarios WHERE email='isaac@ceb.edu'),
   'NUEVO_MENSAJE', 'Nuevo mensaje recibido', 'Tiene un nuevo mensaje interno.',
   '/app/mensajes/');

-- Registra sesiones de autenticación (éxito/fallo).
INSERT INTO sesiones_autenticacion (usuario_id, ip_origen, user_agent, exitoso)
VALUES
  ((SELECT id_usuario FROM usuarios WHERE email='admin@ceb.edu'), '192.168.1.10', 'Mozilla/5.0', 1),
  ((SELECT id_usuario FROM usuarios WHERE email='admin@ceb.edu'), '192.168.1.11', 'Mozilla/5.0', 0);

-- Registra auditoría de una publicación de noticia.
INSERT INTO auditoria (usuario_id, accion, entidad, entidad_id, detalles)
VALUES
  ((SELECT id_usuario FROM usuarios WHERE email='nixon@ceb.edu'),
   'PUBLICAR', 'noticias',
   (SELECT id_noticia FROM noticias WHERE titulo='Semana Cultural 2025'),
   JSON_OBJECT('estado', 'PUBLICADA', 'segmentos', JSON_ARRAY('Curso 6A','ESTUDIANTE')));
/*
======================================================================
RELACIONES (TIPO Y CAMPOS)
----------------------------------------------------------------------
1) roles (1) — (N) usuarios
   - FK usuarios.id_rol → roles.id_rol
   - Tipo: Uno a Muchos (1:N)

2) usuarios (1) — (N) noticias (autor)
   - FK noticias.autor_id → usuarios.id_usuario
   - Tipo: Uno a Muchos (1:N)

3) grupos (N) — (M) usuarios vía miembros_grupo
   - miembros_grupo.id_grupo → grupos.id_grupo
   - miembros_grupo.id_usuario → usuarios.id_usuario
   - Tipo: Muchos a Muchos (N:M)

4) noticias (1) — (N) noticias_destinatarios
   - FK noticias_destinatarios.id_noticia → noticias.id_noticia
   - Tipo: Uno a Muchos (1:N)

5) noticias_destinatarios (N) — (1) grupos (opcional)
   - FK noticias_destinatarios.id_grupo → grupos.id_grupo
   - Tipo: Muchos a Uno (N:1) opcional

6) noticias_destinatarios (N) — (1) roles (opcional)
   - FK noticias_destinatarios.id_rol → roles.id_rol
   - Tipo: Muchos a Uno (N:1) opcional

7) usuarios (1) — (N) calendario_eventos
   - FK calendario_eventos.creado_por → usuarios.id_usuario
   - Tipo: Uno a Muchos (1:N)

8) usuarios (1) — (N) documentos
   - FK documentos.subido_por → usuarios.id_usuario
   - Tipo: Uno a Muchos (1:N)

9) usuarios (1) — (N) mensajes (remitente)
   - FK mensajes.remitente_id → usuarios.id_usuario
   - Tipo: Uno a Muchos (1:N)

10) mensajes (1) — (N) mensajes_destinatarios
    - FK mensajes_destinatarios.id_mensaje → mensajes.id_mensaje
    - Tipo: Uno a Muchos (1:N)

11) usuarios (1) — (N) mensajes_destinatarios (destinatario)
    - FK mensajes_destinatarios.destinatario_id → usuarios.id_usuario
    - Tipo: Uno a Muchos (1:N)

12) usuarios (1) — (N) notificaciones
    - FK notificaciones.usuario_id → usuarios.id_usuario
    - Tipo: Uno a Muchos (1:N)

13) usuarios (1) — (N) sesiones_autenticacion
    - FK sesiones_autenticacion.usuario_id → usuarios.id_usuario
    - Tipo: Uno a Muchos (1:N)

14) usuarios (0..1) — (N) auditoria
    - FK auditoria.usuario_id → usuarios.id_usuario (SET NULL al borrar)
    - Tipo: Opcional Uno a Muchos (0..1:N)
======================================================================
Buenas prácticas aplicadas:
- Sin ON DELETE CASCADE; uso de RESTRICT/SET NULL.
- Índices en FKs y campos de filtrado (estado/fechas).
- Checks para estados booleanos/enums.
- Auditoría y bitácora de sesiones.
- Timestamps y TZ -05:00 por sesión.
- Charset/Collation utf8mb4_spanish_ci (tildes y ñ).
- Estilo SQL consistente (formato y mayúsculas).
======================================================================
*/
