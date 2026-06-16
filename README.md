# Vida-web 🌱

Backend + dashboard de **Vida**: app de hábitos gamificada con tema de vida/naturaleza. Completa **misiones** y **quizzes**, gana **XP** y **monedas**, haz **revivir tu árbol/entorno** (de contaminado a floreciente), compite en **ligas** y personaliza con la **tienda**.

> Reconstrucción limpia (nuevo namespace `@vida/*`, mejor arquitectura y calidad) de una app heredada, manteniendo MySQL y desplegada en AWS a mínimo costo. La app móvil vive en el repo aparte `vida-android`.

## Stack
- **API**: NestJS + TypeScript + Prisma + MySQL · OpenAPI/Swagger · JWT (access + refresh rotatorio)
- **Admin web**: Next.js (App Router) + React + TypeScript
- **DB**: MySQL (esquema en `db/schema.sql`, migraciones con Prisma)
- **Despliegue**: AWS EC2 + **PM2** + **MySQL en la misma instancia** + Nginx/HTTPS (mínimo costo)
- **Push**: Firebase Cloud Messaging · **Media**: S3 + CloudFront

## Estructura del monorepo
```
apps/api        → API REST (sirve al móvil y al admin)
apps/admin      → dashboard de administración (Next.js)
packages/shared → tipos/DTO/contratos compartidos
db              → schema.sql (DDL MySQL) + seeds
docs            → SRS, arquitectura, guía AWS y MER
ecosystem.config.js → configuración de PM2 (vida-api + vida-admin)
```

## Documentación
- [`docs/SRS.md`](docs/SRS.md) — Especificación de requisitos (qué hace Vida).
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — Decisiones técnicas, estructura, datos, seguridad.
- [`docs/MER.uml`](docs/MER.uml) — Modelo Entidad-Relación (PlantUML).
- [`docs/AWS_SETUP.md`](docs/AWS_SETUP.md) — Guía AWS desde cero (EC2 + PM2 + MySQL, mínimo costo).
- [`db/schema.sql`](db/schema.sql) — Script MySQL del esquema.

## Roadmap (fases)
- **Fase 0** ✅ Definición: SRS + Arquitectura + Guía AWS + **MER + script MySQL**.
- **Fase 1** ⏳ API (NestJS + Prisma + MySQL) con el contrato del SRS.
- **Fase 2** Admin web (Next.js).
- **Fase 3** Infra AWS (desde cero, EC2 + PM2 + MySQL).
- **Fase 4** Android (reestructura + seguridad) — repo `vida-android`.
- **Fase 5** CI/CD, verificación end-to-end y cutover (apagar lo viejo).
