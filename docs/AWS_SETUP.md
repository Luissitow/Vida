# Guía AWS desde cero · **Vida-web** (EC2 + PM2 + MySQL · mínimo costo)

> Para alguien **sin cuenta AWS ni dominio**. Despliega `vida-web` (API NestJS + admin Next.js) y **MySQL en la misma instancia EC2**, gestionado con **PM2** y servido por **Nginx + HTTPS**.
> Objetivo de costo: **~$12–18/mes** (1 sola instancia, sin RDS).

⚠️ **Antes de crear recursos:** haz el paso 1.4 (alarma de presupuesto). AWS cobra por uso.

---

## 0. Arquitectura del despliegue

```
                Internet
                   │ 443 (HTTPS)
                   ▼
        ┌─────────────────────────┐   EC2 t4g.small (Amazon Linux 2023 / Ubuntu, ARM)
        │  Nginx (reverse proxy)  │   + Certbot (Let's Encrypt, renovación automática)
        └───────────┬─────────────┘
            ┌────────┴────────┐
            ▼                 ▼
   api.tudominio       admin.tudominio
   (PM2: vida-api)     (PM2: vida-admin)
        :4000               :3000
            │
            ▼
     ┌──────────────┐
     │ MySQL local  │  (mismo EC2, puerto 3306, solo localhost)
     │  base: vida  │
     └──────────────┘
```

| Recurso | Para qué | Costo aprox./mes |
|---------|----------|------------------|
| EC2 `t4g.small` (2 GB, ARM) | Node (PM2) + MySQL + Nginx | ~$12 |
| EBS 30 GB gp3 | disco | ~$2.4 |
| Route 53 hosted zone | DNS | ~$0.50 |
| Dominio (`.app`/`.com`) | | ~$1/mes (≈$12–15/año) |
| Elastic IP (asociada) | IP fija | gratis |
| **Total** | | **~$15/mes** |

> Cuando crezcas: mover MySQL a **RDS** y/o la app a **ECS Fargate** sin reescribir (ver `ARCHITECTURE.md` §11).

---

## 1. Cuenta AWS y seguridad base

### 1.1 Crear cuenta
- https://aws.amazon.com → **Create an AWS Account** → email, nombre `vida-prod`, tarjeta, verificación. Soporte **Basic (gratis)**.

### 1.2 Proteger root
- IAM → activar **MFA** en el usuario root. No usar root a diario.

### 1.3 Usuario IAM para el día a día
- IAM → **Users** → `vida-admin` → política **AdministratorAccess** → activar **MFA**.

### 1.4 Alarma de presupuesto (PRIMERO)
- **Billing → Budgets → Create budget** → Cost budget **$25/mes** → alerta email al 80% y 100%.

### 1.5 Región
- Una sola región, ej. **`us-east-1`** (la más barata). Mantener todo ahí.

---

## 2. Dominio (Route 53)

1. Route 53 → **Registered domains → Register domain**.
2. Buscar: `getvida.app`, `vida.life`, `vidahabits.com`… (`.app` fuerza HTTPS). Comprar (~$12–15/año).
3. Se crea la **hosted zone** automáticamente.
4. Subdominios a usar: `api.tudominio` y `admin.tudominio`.

---

## 3. Lanzar la instancia EC2

1. EC2 → **Launch instance** → nombre `vida-web`.
2. AMI: **Ubuntu Server 24.04 (ARM64)** *(o Amazon Linux 2023 ARM64)*.
3. Tipo: **`t4g.small`** (2 GB RAM — `t4g.micro` 1 GB es muy justo para build de Next.js + MySQL).
4. **Key pair**: crear y descargar `vida.pem` (para SSH).
5. **Security Group** `vida-web-sg`:
   - `22/SSH` → **solo tu IP**
   - `80/HTTP` → 0.0.0.0/0
   - `443/HTTPS` → 0.0.0.0/0
   - *(NO abrir 3306; MySQL queda solo en localhost.)*
6. Almacenamiento: **30 GB gp3**.
7. Lanzar. Luego **EC2 → Elastic IPs → Allocate → Associate** a la instancia (IP fija).

### 3.1 DNS → instancia
- Route 53 → en la hosted zone, crear 2 registros **A**:
  - `api.tudominio` → Elastic IP
  - `admin.tudominio` → Elastic IP

---

## 4. Preparar el servidor (SSH)

```bash
ssh -i vida.pem ubuntu@<ELASTIC_IP>      # Amazon Linux: ec2-user@<IP>

# 1) Actualizar
sudo apt update && sudo apt -y upgrade   # AL2023: sudo dnf -y update

# 2) Node.js LTS (vía NodeSource) + build tools
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt install -y nodejs git build-essential

# 3) pnpm (gestor del monorepo) y PM2 (gestor de procesos)
sudo npm install -g pnpm pm2

# 4) Nginx + Certbot (HTTPS)
sudo apt install -y nginx
sudo snap install --classic certbot && sudo ln -s /snap/bin/certbot /usr/bin/certbot

# 5) MySQL Server (en la misma instancia)
sudo apt install -y mysql-server
sudo systemctl enable --now mysql
sudo mysql_secure_installation        # poner password de root, quitar anónimos, etc.
```

---

## 5. Base de datos (MySQL local)

```bash
# Crear base + usuario de la app (NO usar root para la app)
sudo mysql -u root -p
```
```sql
CREATE DATABASE vida CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'vidaapp'@'localhost' IDENTIFIED BY '<password_fuerte>';
GRANT ALL PRIVILEGES ON vida.* TO 'vidaapp'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```
```bash
# Cargar el esquema del repo
mysql -u vidaapp -p vida < ~/vida-web/db/schema.sql
```
> MySQL escucha solo en `127.0.0.1` (default en Ubuntu) → no expuesto a internet. ✅

---

## 6. Desplegar la app (PM2)

```bash
# Clonar el repo (tras crearlo en GitHub — ver §9)
cd ~ && git clone https://github.com/<tu-usuario>/vida-web.git
cd vida-web
pnpm install

# Variables de entorno (NO se suben a git)
cp apps/api/.env.example apps/api/.env       # editar: DB_URL, JWT_*, ENCRYPTION_KEY, AWS_*, FIREBASE_*
cp apps/admin/.env.example apps/admin/.env    # editar: NEXT_PUBLIC_API_URL=https://api.tudominio

# Build de producción
pnpm --filter @vida/api build
pnpm --filter @vida/admin build

# Migraciones (Prisma) sobre la base ya creada
pnpm --filter @vida/api prisma migrate deploy
```

`ecosystem.config.js` (en la raíz del repo, gestiona ambos procesos con PM2):
```js
module.exports = {
  apps: [
    { name: 'vida-api',   cwd: './apps/api',   script: 'dist/main.js',           env: { PORT: 4000, NODE_ENV: 'production' } },
    { name: 'vida-admin', cwd: './apps/admin', script: 'node_modules/.bin/next', args: 'start -p 3000', env: { NODE_ENV: 'production' } }
  ]
};
```
```bash
pm2 start ecosystem.config.js
pm2 save                  # guarda la lista de procesos
pm2 startup               # genera el servicio systemd (ejecuta el comando que imprime)
pm2 status                # ver estado
pm2 logs                  # ver logs
```

---

## 7. Nginx + HTTPS

`/etc/nginx/sites-available/vida` (Ubuntu):
```nginx
server {
  server_name api.tudominio;
  location / { proxy_pass http://127.0.0.1:4000; proxy_set_header Host $host; proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for; proxy_set_header X-Forwarded-Proto $scheme; }
}
server {
  server_name admin.tudominio;
  location / { proxy_pass http://127.0.0.1:3000; proxy_set_header Host $host; proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for; proxy_set_header X-Forwarded-Proto $scheme; }
}
```
```bash
sudo ln -s /etc/nginx/sites-available/vida /etc/nginx/sites-enabled/vida
sudo nginx -t && sudo systemctl reload nginx

# Emitir certificados (DNS ya debe apuntar a la EC2)
sudo certbot --nginx -d api.tudominio -d admin.tudominio
# Certbot configura HTTPS y renueva solo (timer systemd).
```

---

## 8. Operación y backups

```bash
pm2 monit                                  # monitor en vivo
pm2 restart vida-api                        # reiniciar tras deploy

# Backup diario de MySQL (cron)
mkdir -p ~/backups
echo '0 3 * * * mysqldump -u vidaapp -p"<pass>" vida | gzip > ~/backups/vida-$(date +\%F).sql.gz' | crontab -
```
> Recomendado además: subir los backups a **S3** (`aws s3 cp`) para no perderlos si muere la instancia. Como es 1 sola máquina, **el backup es crítico**.

### Deploy de nuevos cambios
```bash
cd ~/vida-web && git pull
pnpm install
pnpm --filter @vida/api build && pnpm --filter @vida/admin build
pnpm --filter @vida/api prisma migrate deploy
pm2 restart all
```

---

## 9. Subir `vida-web` a GitHub (lo que harás ahora)

En tu máquina, dentro de `vida-web/`:
```bash
git init -b main
git add .
git commit -m "chore: estructura inicial de vida-web (docs, MER, schema)"
# crea el repo vacío en github.com (sin README), luego:
git remote add origin https://github.com/<tu-usuario>/vida-web.git
git push -u origin main
```
> El `.gitignore` ya excluye `node_modules`, `.env`, secretos y builds. **Nunca** subas `.env`, llaves de Firebase ni `.pem`.

---

## 10. Checklist final
- [ ] `https://api.tudominio/health` → 200 con **candado válido**.
- [ ] `https://admin.tudominio` carga el login.
- [ ] `pm2 status` muestra `vida-api` y `vida-admin` *online*.
- [ ] MySQL responde solo en localhost (no accesible desde fuera).
- [ ] Backup diario configurado (y copiándose a S3).
- [ ] Alarma de presupuesto activa.
- [ ] Sin `.env` ni secretos en git.
