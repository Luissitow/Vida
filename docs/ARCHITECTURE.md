# Arquitectura · **Vida**

> Documento de Fase 0. Define el CÓMO técnico. Acompaña a `SRS.md` (el QUÉ) y `AWS_SETUP.md` (la infra).
> Versión 0.1 — borrador para validación.

---

## 1. Visión general

Vida es un sistema de 3 piezas:

```
┌──────────────┐        HTTPS (dominio + cert válido)        ┌───────────────────────┐
│  App Android │ ───────────────────────────────────────────▶│  API REST (NestJS)     │
│ Kotlin/Compose│◀─────────────────────────────────────────── │  /api/v1/*             │
└──────────────┘            JSON + JWT                         │  - auth, users         │
                                                               │  - missions, quizzes   │
┌──────────────┐        HTTPS                                  │  - shop, leagues       │
│ Admin Web    │ ───────────────────────────────────────────▶ │  - notifications, media│
│ Next.js/React│◀─────────────────────────────────────────── └──────────┬─────────────┘
└──────────────┘                                                          │
                                                          ┌───────────────┼───────────────┐
                                                          ▼               ▼               ▼
                                                   ┌────────────┐  ┌────────────┐  ┌────────────┐
                                                   │ RDS MySQL  │  │ S3 + CF    │  │ Firebase   │
                                                   │ (Prisma)   │  │ (media)    │  │ FCM (push) │
                                                   └────────────┘  └────────────┘  └────────────┘
```

**Principio rector:** una **API REST tipada y documentada** como única fuente de verdad; Android y la web admin son clientes. Esto desacopla el móvil del front y permite versionar el contrato.

---

## 2. Decisiones de arquitectura (ADR resumidos)

| # | Decisión | Por qué | Alternativa descartada |
|---|----------|---------|------------------------|
| ADR-1 | **Monorepo** (pnpm + Turborepo) | Compartir tipos/DTO entre API y web, un solo flujo de CI, versionado conjunto. | Repos separados (más fricción para compartir contratos). |
| ADR-2 | **API en NestJS + TypeScript** | Módulos, DI, guards, pipes de validación, **OpenAPI auto**. "Mejor arquitectura" real para servir al móvil. | Express plano (lo actual, sin estructura) / Next API routes (acopla API al front). |
| ADR-3 | **Admin en Next.js (App Router) + React + TS** | Cubre el pedido de React/Next; SSR/SSG; buen DX. Reemplaza las 19 vistas EJS. | Mantener EJS (difícil de mantener). |
| ADR-4 | **Prisma ORM + MySQL (RDS)** | Mantiene MySQL (requisito), añade migraciones versionadas, tipos y seed. | SQL crudo (lo actual, sin migraciones) / cambiar a Postgres (migración innecesaria). |
| ADR-5 | **JWT propio endurecido** | Mínima fricción para el Android existente; control total. Access corto + refresh rotatorio revocable. | AWS Cognito (reescritura de auth en 3 capas). |
| ADR-6 | **Despliegue en 1 EC2 con PM2 + MySQL en la misma instancia (a arranque)** | Mínimo costo (~$15/mes) y operación simple sin Docker; PM2 gestiona los procesos Node y MySQL corre local. Camino a RDS + Fargate sin reescribir. | Docker Compose / Fargate desde día 1 (más caro/complejo). |
| ADR-7 | **Firebase FCM** para push | Ya integrado, gratis, fiable. | SNS (más setup, sin ventaja aquí). |
| ADR-8 | **S3 + CloudFront + presigned URLs** | Media privada y barata con CDN. Estandarizar **AWS SDK v3**. | Servir media desde la EC2 (no escala). |
| ADR-9 | **Secretos en SSM Parameter Store** | Gratis, integra con ECS/EC2, sin secretos en repo. | `.env` en el servidor (frágil). |

---

## 3. Estructura del monorepo

```
vida/
├─ apps/
│  ├─ api/                      # @vida/api — NestJS
│  │  ├─ src/
│  │  │  ├─ main.ts
│  │  │  ├─ app.module.ts
│  │  │  ├─ common/             # guards, interceptors, filters, pipes
│  │  │  ├─ config/             # carga de config + validación de env
│  │  │  ├─ prisma/             # PrismaService
│  │  │  └─ modules/
│  │  │     ├─ auth/            # login, google, refresh, logout, JwtStrategy
│  │  │     ├─ users/           # perfil, stats, rewards, inventory, useItem
│  │  │     ├─ missions/        # listar, completar, summary
│  │  │     ├─ quizzes/         # listar, detalle, completar
│  │  │     ├─ shop/            # listar, comprar
│  │  │     ├─ leagues/         # leaderboard, ligas
│  │  │     ├─ tree/            # nivel/estado del entorno
│  │  │     ├─ notifications/   # FCM (registrar token, enviar)
│  │  │     └─ media/           # presigned URLs S3
│  │  ├─ prisma/
│  │  │  ├─ schema.prisma
│  │  │  ├─ migrations/
│  │  │  └─ seed.ts
│  │  └─ test/
│  └─ admin/                    # @vida/admin — Next.js
│     ├─ app/                   # App Router (login, dashboard, CRUDs)
│     ├─ components/
│     └─ lib/                   # cliente API tipado (usa @vida/shared)
├─ packages/
│  └─ shared/                   # @vida/shared — tipos/DTO/contratos + zod schemas
├─ db/                          # schema.sql (DDL MySQL) + seeds
├─ infra/                       # Terraform (opcional, fase posterior)
├─ docs/                        # SRS.md, ARCHITECTURE.md, AWS_SETUP.md, MER.uml
├─ ecosystem.config.js          # PM2: procesos vida-api + vida-admin
├─ turbo.json
├─ pnpm-workspace.yaml
└─ package.json
```

**Android** vive en repo aparte (`vida-android`) por toolchain distinto (Gradle/Kotlin), consumiendo el contrato de `@vida/shared` (o el OpenAPI generado).

---

## 4. Capas de la API (NestJS)

```
Request → Guard(JWT/Roles) → Pipe(validación DTO) → Controller → Service(lógica) → Prisma(datos)
                                                                       │
                                                              Interceptor(respuesta estándar)
```

- **Controller**: rutas + DTOs (entrada/salida). Documentadas con `@nestjs/swagger`.
- **Service**: reglas de negocio (ej. completar misión = transacción Prisma: validar, otorgar rewards, sumar coins, subir XP del árbol).
- **PrismaService**: acceso a datos; transacciones con `prisma.$transaction`.
- **Common**: `JwtAuthGuard`, `RolesGuard`, `HttpExceptionFilter`, `ResponseInterceptor` (formato `{success,message,data}`), `ValidationPipe` global.
- **Config**: validación de variables de entorno al arrancar (falla rápido si falta un secreto).

---

## 5. Autenticación (flujo)

```
Login (email+pass | Google email)
   └─▶ valida credenciales (bcrypt en server)
   └─▶ emite accessToken (JWT, ~15m) + refreshToken (JWT, persistido hasheado en refresh_token)
Cliente guarda tokens (Android: DataStore cifrado).
Cada request protegido: Authorization: Bearer <accessToken>  → JwtAuthGuard
accessToken expira → POST /auth/refresh con refreshToken
   └─▶ verifica en BD (no revocado, no expirado) → nuevo accessToken
   └─▶ si refresh cerca de expirar → rota (revoca viejo, emite nuevo)
Logout → revoca refreshToken en BD.
```

**Mejora clave de seguridad/rendimiento (RNF-Rendimiento-1):** el email se guarda cifrado **y** se guarda un **índice HMAC determinista** (`emailHash`) para hacer el `WHERE emailHash = ?` directo, eliminando el scan O(n) actual.

---

## 6. Plan de datos (migración)

1. **Dump** de la BD MariaDB actual (esquema + datos) — punto de partida real.
2. Modelar `schema.prisma` a partir del esquema, normalizando nombres y consolidando duplicados (`userMissions`/`userMission`).
3. `prisma migrate` para crear el esquema versionado en una MySQL local (Docker) y luego en RDS.
4. **Script de migración de datos**: copia datos del dump → nuevo esquema, recalculando `emailHash` y separando XP/estado del árbol.
5. `seed.ts` reproducible para datos base (roles, ligas, catálogos, datos demo).
6. Validación de paridad (conteos por tabla, casos de prueba de negocio) antes del cutover.

---

## 7. Seguridad (resumen aplicado)

| Área | Medida |
|------|--------|
| Transporte | HTTPS con cert válido (ACM en CloudFront / Caddy+Let's Encrypt en EC2). Android sin `trustAllCerts`. |
| Secretos | SSM Parameter Store; nada de secretos en git. |
| Passwords | bcrypt (cost ≥ 12) solo server; sin hashing en cliente. |
| PII | Cifrado en reposo (AES-256-GCM) + índice HMAC para búsqueda. |
| Tokens | Access corto + refresh rotatorio revocable, almacenado hasheado. |
| API | `helmet`, CORS estricto (orígenes admin + app), rate limiting, validación de entrada con `class-validator`/`zod`. |
| Red | RDS **privada** (solo accesible desde la EC2/Fargate vía Security Group), no expuesta a internet. |

---

## 8. Android — arquitectura objetivo

```
com.vida.app
├─ data/
│  ├─ remote/        # Retrofit ApiServices + DTOs + interceptors (auth, refresh)
│  ├─ local/         # DataStore (tokens cifrados), Room (cache offline opcional)
│  └─ repository/    # implementaciones
├─ domain/
│  ├─ model/         # modelos de dominio
│  ├─ repository/    # interfaces
│  └─ usecase/       # casos de uso
├─ presentation/     # ViewModels (MVVM) + estados de UI
├─ ui/
│  ├─ screens/       # Compose por feature (auth, dashboard, missions, quizzes, shop, rankings, profile)
│  ├─ components/    # componentes reutilizables
│  └─ theme/
├─ di/               # módulos Hilt (NetworkModule SIN trustAll)
└─ core/             # util, constantes, Result/Either
```

**Cambios vs. actual:**
- Unificar la estructura inconsistente (hoy conviven `core/` y `Domain/`, `data/repository` y `core/repository`).
- `NetworkModule`: cliente OkHttp **seguro**; baseUrl por **product flavor** (`dev`/`staging`/`prod`) vía `BuildConfig`, apuntando al **dominio** (no IP).
- Migrar `kapt` → **KSP**; actualizar Hilt/BoM; limpiar `libs.versions.toml`.
- Quitar `jbcrypt`; tokens en DataStore cifrado; interceptor que refresca el access token automáticamente.
- Renombrar paquete `com.example.habby_app` → `com.vida.app` (rename global) y variables/branding a "Vida".

---

## 9. Entornos y configuración

| Entorno | API/Admin | DB | Uso |
|---------|-----------|----|-----|
| **local/dev** | `pnpm dev` (NestJS + Next) | MySQL local (o Docker) | desarrollo |
| **prod** | EC2 + **PM2** | **MySQL en la misma EC2** | producción (arranque) |
| **escalado** | ECS Fargate | RDS | cuando crezca |

Config por entorno vía variables (validadas al arrancar). Android: flavors `dev`/`staging`/`prod`.

---

## 10. CI/CD (GitHub Actions)

- **CI** en PR: lint + typecheck + tests (API y shared) + build Android (`assembleDebug`).
- **CD** en merge a `main`: SSH a la EC2 → `git pull` → `pnpm install` → `build` → `prisma migrate deploy` → `pm2 restart all`.
- Migraciones Prisma aplicadas en el deploy (`prisma migrate deploy`).
- Secrets de CI en GitHub Actions; secrets de runtime en SSM.

---

## 11. Camino de escalado (sin reescritura)

`1 EC2 (PM2 + MySQL local)`  →  `EC2 (PM2) + RDS`  →  `ECS Fargate (autoscaling) + ALB + RDS Multi-AZ + WAF`.
Como los servicios ya son contenedores stateless con estado en RDS/S3, escalar es cambiar el plano de cómputo (infra/Terraform), no el código.
