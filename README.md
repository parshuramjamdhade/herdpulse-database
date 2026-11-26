# HerdPulse Database (`herdpulse-database`)

PostgreSQL 16 schema and initialization scripts for **HerdPulse** (*"Smart Farming. Smarter Herds."*).  
This repository is standalone and can be deployed **with Docker**, **without Docker on a Linux VM (IaaS)**, or on **Azure Database for PostgreSQL (PaaS)**.

---

## Repository Contents

- `01-extensions.sql`: Enables the `pgcrypto` extension (required for `gen_random_uuid()` primary keys).
- `02-schema.sql`: Creates all 13 normalized tables (`farms`, `users`, `shed_records`, `cows`, `milk_records`, `vaccination_records`, `health_records`, `task_schedules`, `task_logs`, `feed_records`, `water_records`, `cleaning_records`, `activity_logs`), foreign keys, check constraints, unique constraints, and performance indexes.

> **Note on Seed Data:** Demo farm data (20 cows `COW-001`..`COW-020`, 14-day milk logs, vaccinations, and daily schedules) is populated by the backend's `seed_cli.py` (or automatically on backend startup when `AUTO_SEED_DEMO=true`) because it generates `bcrypt` password hashes and dynamic dates relative to today.

---

## Option 1: Run with Docker (VM or Local Machine)

### 1. Start PostgreSQL 16 Container
```bash
docker run -d \
  --name herdpulse-postgres \
  --restart unless-stopped \
  -e POSTGRES_USER=postgres \
  -e POSTGRES_PASSWORD=StrongDbPassword@123 \
  -e POSTGRES_DB=herdpulse \
  -p 5432:5432 \
  -v herdpulse_pgdata:/var/lib/postgresql/data \
  postgres:16-alpine
```

### 2. Initialize Extensions & Schema
```bash
docker exec -i herdpulse-postgres psql -U postgres -d herdpulse < 01-extensions.sql
docker exec -i herdpulse-postgres psql -U postgres -d herdpulse < 02-schema.sql
```

### 3. Verify Tables
```bash
docker exec -it herdpulse-postgres psql -U postgres -d herdpulse -c "\dt"
```

### Connection String for Backend
- Same machine: `postgresql+psycopg2://postgres:StrongDbPassword@123@localhost:5432/herdpulse`
- From another VM: `postgresql+psycopg2://postgres:StrongDbPassword@123@<DB_VM_PUBLIC_OR_PRIVATE_IP>:5432/herdpulse`

---

## Option 2: Run Without Docker on Ubuntu / Debian VM (IaaS)

### Step 1: Open Port 5432 in VM Firewall / Cloud NSG
In Azure NSG, AWS Security Group, or UFW, allow inbound TCP on port **5432** (ideally restricted to your Backend VM IP and your admin IP):
```bash
sudo ufw allow 5432/tcp
```

### Step 2: Install PostgreSQL 16
```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y postgresql postgresql-contrib
sudo systemctl enable --now postgresql
sudo systemctl status postgresql
```

### Step 3: Allow Remote Connections from Backend VM
1. Edit `postgresql.conf` (replace `16` with your installed version if different):
   ```bash
   sudo nano /etc/postgresql/16/main/postgresql.conf
   ```
   Uncomment and set:
   ```text
   listen_addresses = '*'
   ```

2. Edit `pg_hba.conf`:
   ```bash
   sudo nano /etc/postgresql/16/main/pg_hba.conf
   ```
   Add at the bottom (replace `0.0.0.0/0` with `<BACKEND_VM_IP>/32` in production):
   ```text
   host    all             all             0.0.0.0/0               scram-sha-256
   ```

3. Restart PostgreSQL:
   ```bash
   sudo systemctl restart postgresql
   ```

### Step 4: Set Password, Create Database & Run SQL Scripts
```bash
# Set postgres password
sudo -u postgres psql -c "ALTER USER postgres PASSWORD 'StrongDbPassword@123';"

# Create database
sudo -u postgres psql -c "CREATE DATABASE herdpulse;"

# Run initialization scripts
sudo -u postgres psql -d herdpulse -f 01-extensions.sql
sudo -u postgres psql -d herdpulse -f 02-schema.sql
```

### Step 5: Connect Using pgAdmin 4 (Optional)
1. Open **pgAdmin 4** -> Right-click **Servers** -> **Register** -> **Server...**
2. **General Tab:** Name = `HerdPulse-VM-DB`
3. **Connection Tab:**
   - Host: `<DB_VM_IP>`
   - Port: `5432`
   - Maintenance DB: `postgres`
   - Username: `postgres`
   - Password: `StrongDbPassword@123`
4. Click **Save** and expand `Databases -> herdpulse -> Schemas -> public -> Tables`.

---

## Option 3: Azure Database for PostgreSQL — Flexible Server (PaaS)

1. Open [Azure Portal](https://portal.azure.com) -> search **Azure Database for PostgreSQL flexible servers** -> **Create**.
2. Set **PostgreSQL version** to `16`, configure Admin username (e.g. `herdpulseadmin`) & strong password.
3. Under **Networking**, choose **Public access** (or VNet integration) and add your local/Backend VM IP addresses.
4. Connect via `psql` or pgAdmin 4 with **SSL Mode = Require**, create the database `herdpulse`, and execute `01-extensions.sql`.
5. Run `alembic upgrade head` from `herdpulse-backend` (or run `02-schema.sql`).

### Connection String for Azure PaaS
```text
postgresql+psycopg2://<ADMIN_USER>:<PASSWORD>@<SERVER_NAME>.postgres.database.azure.com:5432/herdpulse?sslmode=require
```

---

## Verification Queries

Run inside `psql` or pgAdmin Query Tool on `herdpulse`:
```sql
-- 1. Verify pgcrypto extension
SELECT extname, extversion FROM pg_extension WHERE extname = 'pgcrypto';

-- 2. Verify all 13 tables exist
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public'
ORDER BY table_name;

-- 3. After running backend seed_cli.py, verify 20 cows exist
SELECT cow_id, name, breed, lactation_status, health_status FROM cows ORDER BY cow_id;
```

---

## Troubleshooting

| Issue | Fix |
|---|---|
| `connection refused` on port `5432` | Confirm `listen_addresses = '*'` in `postgresql.conf`, restart PostgreSQL, and verify Cloud NSG/UFW allows TCP `5432`. |
| `no pg_hba.conf entry for host` | Add `host all all <BACKEND_IP>/32 scram-sha-256` to `pg_hba.conf` and restart PostgreSQL. |
| `function gen_random_uuid() does not exist` | Run `01-extensions.sql` on the `herdpulse` database (`CREATE EXTENSION IF NOT EXISTS pgcrypto;`). |
| `FATAL: password authentication failed` | Verify special characters in passwords are URL-encoded in `DATABASE_URL` (e.g., `@` -> `%40`). |
