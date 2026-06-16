# SRS — Especificación de Requisitos de Software · **Vida**

> Documento de Fase 0. Define QUÉ debe hacer Vida (no el cómo técnico — eso está en `ARCHITECTURE.md`).
> Estado: **borrador para validación**. Versión 0.1.

---

## 1. Introducción

### 1.1 Propósito
**Vida** es una app de hábitos **gamificada con tema de vida/naturaleza**. El usuario adopta hábitos sostenibles completando **misiones** y **quizzes**; con cada logro gana **experiencia (XP)** y **monedas**, y hace **revivir un entorno/árbol** que evoluciona de un estado *contaminado* hacia uno *floreciente*. Compite en **ligas/ranking** y personaliza su experiencia con ítems comprados en una **tienda**.

Este documento es la reconstrucción limpia de una app heredada ("Habby/Habitree"), bajo nuevo namespace (`com.vida.*`, `@vida/*`) y mejor arquitectura.

### 1.2 Alcance
- **App móvil Android** (usuario final): jugar, progresar, competir, comprar.
- **API REST** (backend): lógica de negocio, datos, auth, push.
- **Dashboard web admin** (administradores): gestionar contenido (misiones, quizzes, tienda, ligas, recompensas, notificaciones) y usuarios.

### 1.3 Definiciones
| Término | Significado |
|--------|-------------|
| XP / experiencia | Puntos que suben el nivel del árbol del usuario. |
| Nivel de árbol | Acumulado de XP; determina el **estado visual del entorno**. |
| Estado del entorno | Etapa visual (contaminado → recuperación → floreciente), derivada del nivel. |
| Coins / monedas | Moneda virtual para comprar en la tienda. |
| Misión | Tarea de hábito sostenible que otorga XP + recompensas al completarse. |
| Quiz | Cuestionario educativo con preguntas; otorga XP + recompensas. |
| Recompensa (reward) | Beneficio al completar misión/quiz. Tipos: monetary, nonMonetary, status, boost, impact. |
| Ítem | Producto de la tienda (cosmético/estado del árbol). |
| Liga | Agrupación competitiva en el ranking. |

### 1.4 Categorías ecológicas (de las misiones)
`Awareness`, `Consumption`, `Energy`, `Nature`, `Transport`, `Waste`, `Water`.
*(Confirmadas en el código actual — el resumen por usuario agrupa el valor por estas 7 categorías.)*

---

## 2. Actores y roles

| Actor | Descripción | Plataforma |
|-------|-------------|-----------|
| **Usuario** | Persona que usa la app para construir hábitos. | Android |
| **Administrador** | Gestiona contenido y usuarios (RBAC; rol admin = `IDRol` elevado). | Web admin |
| **Sistema/Backend** | Aplica reglas, persiste datos, envía push. | API |

> RBAC: el `user` tiene `IDRol`. Mínimo dos roles: `user` y `admin`. Diseñar tabla `role` + `permission` para crecer (ej. moderador, editor de contenido).

---

## 3. Requisitos funcionales

### RF-1 · Autenticación y cuenta
- **RF-1.1** Registro con email + contraseña (`/signup`). Se crea el usuario y su **árbol nivel 1**.
- **RF-1.2** Login con email + contraseña → devuelve `accessToken` + `refreshToken` + datos de usuario.
- **RF-1.3** Login con **Google Sign-In** (por email).
- **RF-1.4** Refresh de token con rotación (renovar refresh si está por expirar).
- **RF-1.5** Logout (invalida el refresh token).
- **RF-1.6** Editar perfil (nombre, email, género, fecha de nacimiento).
- **RF-1.7** Cambiar contraseña.
- **RF-1.8** Datos PII del usuario (nombre, email, género, fecha) **cifrados en reposo**; contraseña con bcrypt.
- *(Mejora obligatoria — ver §7: el login actual hace un scan O(n) desencriptando TODOS los emails; Vida usará un índice ciego/HMAC del email para lookup directo.)*

### RF-2 · Misiones
- **RF-2.1** Listar misiones disponibles con su estado para el usuario (completada/no) y sus recompensas.
- **RF-2.2** Completar una misión (transaccional):
  - No se puede completar dos veces.
  - La misión debe estar `available`.
  - Otorga las recompensas asociadas (inserta en recompensas del usuario).
  - Las recompensas `monetary` suman `coins` al usuario.
  - Suma `experience` de la misión al **nivel del árbol** (crea el árbol si no existe).
  - Devuelve: XP ganado, nuevo nivel de árbol, recompensas, coins añadidas, coins actuales.
- **RF-2.3** Resumen por usuario: total acumulado por **categoría ecológica** (las 7 de §1.4).
- **RF-2.4 (admin)** CRUD de misiones (categoría, descripción, experiencia, valor, disponibilidad) y asignación de recompensas.

### RF-3 · Quizzes
- **RF-3.1** Listar quizzes disponibles con estado por usuario, recompensas y preguntas.
- **RF-3.2** Obtener un quiz por ID con sus preguntas (`question`, `answer`, `wrongAnswers`) y recompensas.
- **RF-3.3** Completar un quiz (transaccional): mismas reglas que misión (no repetir, debe estar disponible, otorga recompensas, suma `experience` al árbol).
- **RF-3.4 (admin)** CRUD de quizzes y preguntas, y asignación de recompensas.

### RF-4 · Recompensas
- **RF-4.1** Tipos: `monetary` (suma coins), `nonMonetary`, `status` (estado/cosmético), `boost` (coins extra), `impact` (coins extra de impacto).
- **RF-4.2** Listar recompensas obtenidas por el usuario.
- **RF-4.3 (admin)** CRUD de recompensas y subtipos; vincular a misiones/quizzes.

### RF-5 · Árbol / entorno (mecánica central)
- **RF-5.1** Cada usuario tiene un **árbol** con un nivel (acumulador de XP).
- **RF-5.2** El **estado visual del entorno** se deriva del nivel por **umbrales** (de *contaminado* a *floreciente*; la app heredada tenía ~16 estados). Los umbrales son **configurables**.
- **RF-5.3** Mostrar el estado actual y progreso hacia el siguiente.

### RF-6 · Tienda e inventario
- **RF-6.1** Listar ítems de la tienda con precio, categoría, estado, imagen (URL firmada de S3) y si ya fue comprado por el usuario.
- **RF-6.2** Comprar ítem (transaccional): no recomprar; validar `coins >= price`; descontar coins; registrar compra; añadir al inventario (no equipado).
- **RF-6.3** Inventario del usuario (ítems comprados, con imagen).
- **RF-6.4** Equipar/desequipar ítem (solo uno activo; `IDItem = 0` desequipa).
- **RF-6.5** Obtener ítem activo del usuario.
- **RF-6.6 (admin)** CRUD de ítems de tienda (con subida de imagen a S3).

### RF-7 · Ligas y ranking
- **RF-7.1** Leaderboard: top usuarios por nivel de árbol, con su liga.
- **RF-7.2 (admin)** Gestionar ligas y asignación de ranking.

### RF-8 · Notificaciones push
- **RF-8.1** Registro del token FCM del dispositivo.
- **RF-8.2 (admin)** Enviar notificaciones (individuales/segmentadas) vía Firebase Cloud Messaging.
- **RF-8.3** Recepción y manejo de push en la app (foreground/background).

### RF-9 · Estadísticas / perfil
- **RF-9.1** Stats del usuario: datos + nivel de árbol.
- **RF-9.2** Resumen de misiones por categoría (RF-2.3).

### RF-10 · Administración (web)
- **RF-10.1** Login admin (RBAC).
- **RF-10.2** Gestión de usuarios (listar, editar, baja lógica `deleted`).
- **RF-10.3** Dashboards de contenido: misiones, quizzes, tienda, ligas, recompensas, notificaciones (paridad con las 19 vistas EJS actuales).

---

## 4. Modelo de datos (entidades actuales → Vida)

> Derivado del SQL real de la app heredada. En Vida se modela en Prisma (`schema.prisma`) con migraciones. Nombres se normalizan a `snake_case`/`camelCase` consistente y en inglés.

**Núcleo**
- `user`: id, name*, email*, gender*, dateOfBirth*, coins, password(bcrypt), activeItem, roleId, deleted. *(\* = cifrado en reposo)*
- `role` / `permission` (RBAC; hoy solo hay `IDRol` plano).
- `tree`: id, userId, level (XP acumulado). *(1:1 con user)*
- `refresh_token`: userId, token(hash), expiresAt.

**Contenido / progreso**
- `mission`: id, category, description, experience, value, available.
- `userMissions`: userId, missionId, status. *(consolidar con la tabla duplicada `userMission` que une evidence/notification)*
- `quiz`: id, category, description, dateOfCreation, experience, responseVerification, available.
- `question`: id, quizId, question, answer, wrongAnswers.
- `userQuizzes`: userId, quizId, status.

**Recompensas**
- `rewards`: id, name, description, type, value, available.
- `monetaryReward` / `statusReward` / `boostReward` / `impactReward` (subtipos 1:1 con reward).
- `missionRewards` (misión↔reward), `quizRewards` (quiz↔reward), `userRewards` (usuario↔reward).

**Tienda**
- `shop`: id, name, state, category, price, image_name.
- `userShop`: id, userId, itemId, transaction(uuid), purchaseAmount, pointsEarned, purchaseDate.
- `inventory`: id, userId, itemId, quantity, status (1=equipado).

**Competencia**
- `Leagues`: id, league.
- `ranking`: treeId, leagueId.

**Otros (heredados)**
- `evidence`: id, dateOfSubmission, validation. *(soporte futuro de evidencias de misión)*
- `notification`: id, description.

> Diagrama ER y `schema.prisma` final se entregan en Fase 1 tras un *dump* de la BD real para confirmar tipos/columnas.

---

## 5. Requisitos no funcionales

| Código | Requisito |
|--------|-----------|
| **RNF-Seguridad-1** | Toda comunicación sobre **HTTPS con certificado válido** (dominio real + ACM/Let's Encrypt). **Prohibido** confiar en certificados arbitrarios (corregir el `trustAllCerts` actual del Android). |
| **RNF-Seguridad-2** | Secretos (DB, JWT, Firebase, S3) **fuera del código** (AWS SSM Parameter Store). |
| **RNF-Seguridad-3** | Contraseñas con bcrypt **solo en servidor** (quitar `jbcrypt` del cliente). PII cifrada en reposo. |
| **RNF-Seguridad-4** | JWT access corto (~15 min) + refresh rotatorio revocable. Rate limiting, CORS estricto, headers de seguridad (Helmet). |
| **RNF-Rendimiento-1** | Login/búsqueda de usuario en **O(log n)/O(1)** mediante índice del email (no scan O(n) desencriptando todos). |
| **RNF-Rendimiento-2** | Respuestas de API p95 < 500 ms en operaciones de lectura típicas. |
| **RNF-Disponibilidad** | Arranque mínimo costo (single instance) con camino claro a alta disponibilidad (Fargate/RDS Multi-AZ) sin reescritura. |
| **RNF-Escalabilidad** | Contenedores stateless; estado en RDS/S3; escalado horizontal posible. |
| **RNF-Costo** | Infra de arranque objetivo **~$25–40/mes**. |
| **RNF-Mantenibilidad** | TypeScript estricto, lint/format, arquitectura modular, tests, migraciones versionadas, CI. |
| **RNF-i18n** | Soporte español (primario) e inglés. |
| **RNF-Observabilidad** | Logs estructurados, healthchecks, alarma de presupuesto AWS. |
| **RNF-Compatibilidad** | Android `minSdk` razonable (revisar: hoy 33; evaluar bajar a 26–28 para alcance), `targetSdk` al día. |

---

## 6. Contrato de API (resumen — se formaliza en OpenAPI/Swagger)

> Endpoints actuales que Vida debe cubrir (origen: `api-habi3/src/routes/*`). En Vida se versiona bajo `/api/v1`.

**Auth/usuarios** — `/users`
`POST /login` · `POST /login/google` · `POST /signup` · `POST /refresh-token` · `POST /logout` ·
`GET /stats/:id` · `GET /stats2/:id` (resumen misiones) · `PUT /edit/:id` · `PATCH /changepasswd/:id` ·
`GET /rewards/:id` · `GET /leaderboard` · `GET /inventory/:id` · `POST /useitem` · `GET /activeitem/:id`

**Misiones** — `/missions`
`GET /:userId` (con estado por usuario) · `GET /user/:id` · `POST /complete`

**Quizzes** — `/quizzes`
`GET /user/:id` · `GET /:quizId` · `POST /complete`

**Tienda** — `/shop`
`GET /:userId` · `POST /buy`

> Todos excepto login/signup/refresh requieren `Authorization: Bearer <accessToken>`.
> Respuesta estándar: `{ success, message, data }`.

---

## 7. Deuda técnica detectada (a corregir en Vida)

1. **TLS deshabilitado en Android** (`trustAllCerts` + `hostnameVerifier{true}`, `usesCleartextTraffic`) → **vulnerable a MITM**. *(Crítico.)*
2. **Base URL hardcodeada como IP** (`https://18.216.73.22/`) → usar dominio + flavors/BuildConfig.
3. **Login O(n)**: desencripta el email de todos los usuarios en cada login → no escala. Usar índice HMAC del email.
4. **Secretos en código** (session secret hardcodeado en `index.js`).
5. **Tablas duplicadas/inconsistentes** (`userMissions` vs `userMission`).
6. **`tree.level` mezcla XP y nivel** → separar XP (acumulado) de estado/nivel derivado.
7. **Dependencias basura/redundantes** (`expres@0.0.5`, `bcrypt`+`bcryptjs`, AWS SDK v2 y v3).
8. **Sin migraciones, sin tests, sin CI.**

---

## 8. Fuera de alcance (v1)
- Pagos reales / compras in-app con dinero real.
- iOS nativo (la arquitectura no lo impide a futuro).
- Funciones sociales avanzadas (amigos, chat) más allá del ranking.

---

## 9. Criterios de aceptación (v1)
- Un usuario puede registrarse, iniciar sesión (email y Google), completar misiones y quizzes, ver subir su árbol, ganar/gastar coins, comprar/equipar ítems, y ver el ranking — **todo sobre HTTPS válido**.
- Un admin puede gestionar todo el contenido desde la web.
- La app no acepta certificados inválidos.
- Infra desplegada en la cuenta AWS del propietario dentro del presupuesto objetivo.
