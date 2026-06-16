-- =====================================================================
--  Vida · Esquema MySQL (DDL)
--  Motor: InnoDB · Charset: utf8mb4 · Convención: snake_case
--  Uso:  mysql -u root -p < schema.sql
--  Nota: deriva de docs/MER.uml. Las migraciones versionadas (Prisma)
--        se generan a partir de este esquema en la Fase 1.
-- =====================================================================

CREATE DATABASE IF NOT EXISTS vida
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE vida;

SET FOREIGN_KEY_CHECKS = 0;

-- ---------------------------------------------------------------------
--  RBAC
-- ---------------------------------------------------------------------
CREATE TABLE roles (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  name         VARCHAR(50)  NOT NULL UNIQUE,
  description  VARCHAR(255) NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE permissions (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  code         VARCHAR(100) NOT NULL UNIQUE,
  description  VARCHAR(255) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE role_permissions (
  role_id        INT NOT NULL,
  permission_id  INT NOT NULL,
  PRIMARY KEY (role_id, permission_id),
  CONSTRAINT fk_rp_role       FOREIGN KEY (role_id)       REFERENCES roles(id)       ON DELETE CASCADE,
  CONSTRAINT fk_rp_permission FOREIGN KEY (permission_id) REFERENCES permissions(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Usuarios (PII cifrada en reposo + índice HMAC del email)
-- ---------------------------------------------------------------------
CREATE TABLE users (
  id              INT AUTO_INCREMENT PRIMARY KEY,
  role_id         INT NOT NULL,
  name            VARBINARY(512) NULL,            -- cifrado AES-256-GCM
  email           VARBINARY(512) NULL,            -- cifrado
  email_hash      CHAR(64) NOT NULL,              -- HMAC-SHA256(email) para lookup O(1)
  gender          VARBINARY(256) NULL,            -- cifrado
  date_of_birth   VARBINARY(256) NULL,            -- cifrado
  password_hash   VARCHAR(255) NULL,              -- bcrypt (NULL si solo Google)
  auth_provider   ENUM('local','google') NOT NULL DEFAULT 'local',
  coins           INT NOT NULL DEFAULT 0,
  active_item_id  INT NULL,
  deleted         TINYINT NOT NULL DEFAULT 0,
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_users_email_hash (email_hash),
  KEY idx_users_role (role_id),
  KEY idx_users_deleted (deleted),
  CONSTRAINT fk_users_role FOREIGN KEY (role_id) REFERENCES roles(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE refresh_tokens (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,
  token_hash  CHAR(64) NOT NULL,                  -- hash del refresh token
  expires_at  DATETIME NOT NULL,
  revoked     TINYINT NOT NULL DEFAULT 0,
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_refresh_token (token_hash),
  KEY idx_refresh_user (user_id),
  CONSTRAINT fk_refresh_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE device_tokens (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,
  fcm_token   VARCHAR(255) NOT NULL,
  platform    VARCHAR(20) NULL,
  updated_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_fcm_token (fcm_token),
  KEY idx_device_user (user_id),
  CONSTRAINT fk_device_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Árbol / entorno
-- ---------------------------------------------------------------------
CREATE TABLE trees (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,
  xp          INT NOT NULL DEFAULT 0,
  updated_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_tree_user (user_id),
  CONSTRAINT fk_tree_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE tree_states (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(50) NOT NULL,
  min_xp      INT NOT NULL,                       -- umbral de XP para alcanzar el estado
  image_name  VARCHAR(255) NULL,
  sort_order  INT NOT NULL DEFAULT 0,
  KEY idx_tree_states_minxp (min_xp)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Misiones
-- ---------------------------------------------------------------------
CREATE TABLE missions (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  category     ENUM('awareness','consumption','energy','nature','transport','waste','water') NOT NULL,
  description  TEXT NULL,
  experience   INT NOT NULL DEFAULT 0,
  value        INT NOT NULL DEFAULT 0,
  available    TINYINT NOT NULL DEFAULT 1,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_missions_available (available)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE user_missions (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  user_id       INT NOT NULL,
  mission_id    INT NOT NULL,
  status        TINYINT NOT NULL DEFAULT 1,        -- 1 = completada
  completed_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_user_mission (user_id, mission_id),
  KEY idx_um_mission (mission_id),
  CONSTRAINT fk_um_user    FOREIGN KEY (user_id)    REFERENCES users(id)    ON DELETE CASCADE,
  CONSTRAINT fk_um_mission FOREIGN KEY (mission_id) REFERENCES missions(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Quizzes
-- ---------------------------------------------------------------------
CREATE TABLE quizzes (
  id                     INT AUTO_INCREMENT PRIMARY KEY,
  category               ENUM('awareness','consumption','energy','nature','transport','waste','water') NOT NULL,
  description            TEXT NULL,
  experience             INT NOT NULL DEFAULT 0,
  response_verification  TINYINT NOT NULL DEFAULT 0,
  available              TINYINT NOT NULL DEFAULT 1,
  created_at             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_quizzes_available (available)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE questions (
  id             INT AUTO_INCREMENT PRIMARY KEY,
  quiz_id        INT NOT NULL,
  question       TEXT NOT NULL,
  answer         VARCHAR(255) NOT NULL,
  wrong_answers  JSON NULL,
  KEY idx_questions_quiz (quiz_id),
  CONSTRAINT fk_questions_quiz FOREIGN KEY (quiz_id) REFERENCES quizzes(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE user_quizzes (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  user_id       INT NOT NULL,
  quiz_id       INT NOT NULL,
  status        TINYINT NOT NULL DEFAULT 1,
  completed_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_user_quiz (user_id, quiz_id),
  KEY idx_uq_quiz (quiz_id),
  CONSTRAINT fk_uq_user FOREIGN KEY (user_id) REFERENCES users(id)   ON DELETE CASCADE,
  CONSTRAINT fk_uq_quiz FOREIGN KEY (quiz_id) REFERENCES quizzes(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Recompensas (tabla base + subtipos 1:1)
-- ---------------------------------------------------------------------
CREATE TABLE rewards (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  name         VARCHAR(100) NOT NULL,
  description  VARCHAR(255) NULL,
  type         ENUM('monetary','non_monetary','status','boost','impact') NOT NULL,
  value        INT NOT NULL DEFAULT 0,
  available    TINYINT NOT NULL DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE monetary_rewards (
  reward_id     INT PRIMARY KEY,
  value         INT NOT NULL DEFAULT 0,
  date_received DATETIME NULL,
  expires_at    DATETIME NULL,
  CONSTRAINT fk_monetary_reward FOREIGN KEY (reward_id) REFERENCES rewards(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE status_rewards (
  reward_id  INT PRIMARY KEY,
  name       VARCHAR(100) NULL,
  CONSTRAINT fk_status_reward FOREIGN KEY (reward_id) REFERENCES rewards(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE boost_rewards (
  reward_id    INT PRIMARY KEY,
  extra_coins  INT NOT NULL DEFAULT 0,
  CONSTRAINT fk_boost_reward FOREIGN KEY (reward_id) REFERENCES rewards(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE impact_rewards (
  reward_id    INT PRIMARY KEY,
  extra_coins  INT NOT NULL DEFAULT 0,
  CONSTRAINT fk_impact_reward FOREIGN KEY (reward_id) REFERENCES rewards(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE mission_rewards (
  mission_id  INT NOT NULL,
  reward_id   INT NOT NULL,
  PRIMARY KEY (mission_id, reward_id),
  CONSTRAINT fk_mr_mission FOREIGN KEY (mission_id) REFERENCES missions(id) ON DELETE CASCADE,
  CONSTRAINT fk_mr_reward  FOREIGN KEY (reward_id)  REFERENCES rewards(id)  ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE quiz_rewards (
  quiz_id    INT NOT NULL,
  reward_id  INT NOT NULL,
  PRIMARY KEY (quiz_id, reward_id),
  CONSTRAINT fk_qr_quiz   FOREIGN KEY (quiz_id)   REFERENCES quizzes(id) ON DELETE CASCADE,
  CONSTRAINT fk_qr_reward FOREIGN KEY (reward_id) REFERENCES rewards(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE user_rewards (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,
  reward_id   INT NOT NULL,
  granted_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_ur_user (user_id),
  KEY idx_ur_reward (reward_id),
  CONSTRAINT fk_ur_user   FOREIGN KEY (user_id)   REFERENCES users(id)   ON DELETE CASCADE,
  CONSTRAINT fk_ur_reward FOREIGN KEY (reward_id) REFERENCES rewards(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Tienda / inventario
-- ---------------------------------------------------------------------
CREATE TABLE shop_items (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(100) NOT NULL,
  state       VARCHAR(50) NULL,
  category    VARCHAR(50) NULL,
  price       INT NOT NULL DEFAULT 0,
  image_name  VARCHAR(255) NULL,
  available   TINYINT NOT NULL DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE user_purchases (
  id               INT AUTO_INCREMENT PRIMARY KEY,
  user_id          INT NOT NULL,
  item_id          INT NOT NULL,
  transaction      CHAR(36) NOT NULL,             -- UUID de la transacción
  purchase_amount  INT NOT NULL DEFAULT 1,
  points_earned    INT NOT NULL DEFAULT 0,
  purchased_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_user_item_purchase (user_id, item_id),
  KEY idx_up_item (item_id),
  CONSTRAINT fk_up_user FOREIGN KEY (user_id) REFERENCES users(id)      ON DELETE CASCADE,
  CONSTRAINT fk_up_item FOREIGN KEY (item_id) REFERENCES shop_items(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE inventory (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  user_id      INT NOT NULL,
  item_id      INT NOT NULL,
  quantity     INT NOT NULL DEFAULT 1,
  is_equipped  TINYINT NOT NULL DEFAULT 0,        -- 1 = equipado (solo uno por usuario)
  UNIQUE KEY uq_user_item_inv (user_id, item_id),
  KEY idx_inv_item (item_id),
  CONSTRAINT fk_inv_user FOREIGN KEY (user_id) REFERENCES users(id)      ON DELETE CASCADE,
  CONSTRAINT fk_inv_item FOREIGN KEY (item_id) REFERENCES shop_items(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- FK del ítem activo del usuario (se añade aquí porque shop_items se crea después de users)
ALTER TABLE users
  ADD CONSTRAINT fk_users_active_item
  FOREIGN KEY (active_item_id) REFERENCES shop_items(id) ON DELETE SET NULL;

-- ---------------------------------------------------------------------
--  Ligas / ranking
-- ---------------------------------------------------------------------
CREATE TABLE leagues (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(50) NOT NULL,
  min_xp      INT NOT NULL DEFAULT 0,
  sort_order  INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE rankings (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  tree_id     INT NOT NULL,
  league_id   INT NOT NULL,
  position    INT NULL,
  UNIQUE KEY uq_ranking_tree (tree_id),
  KEY idx_ranking_league (league_id),
  CONSTRAINT fk_ranking_tree   FOREIGN KEY (tree_id)   REFERENCES trees(id)   ON DELETE CASCADE,
  CONSTRAINT fk_ranking_league FOREIGN KEY (league_id) REFERENCES leagues(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
--  Notificaciones (log/envíos admin)
-- ---------------------------------------------------------------------
CREATE TABLE notifications (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  title        VARCHAR(150) NULL,
  description  TEXT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

SET FOREIGN_KEY_CHECKS = 1;

-- =====================================================================
--  SEED MÍNIMO (datos base)
-- =====================================================================
INSERT INTO roles (name, description) VALUES
  ('user',  'Usuario final de la app'),
  ('admin', 'Administrador del dashboard');

INSERT INTO tree_states (name, min_xp, sort_order) VALUES
  ('contaminated', 0,   1),
  ('recovering',   100, 2),
  ('stable',       300, 3),
  ('flourishing',  600, 4);

INSERT INTO leagues (name, min_xp, sort_order) VALUES
  ('Bronce', 0,   1),
  ('Plata',  300, 2),
  ('Oro',    700, 3);

-- Nota: el usuario admin se crea con un hash bcrypt generado por la API
-- (no insertar contraseñas en texto plano). Ejemplo de inserción posterior:
--   INSERT INTO users (role_id, email, email_hash, password_hash, auth_provider, coins)
--   VALUES ((SELECT id FROM roles WHERE name='admin'), <email_cifrado>, <hmac>, <bcrypt>, 'local', 0);
