-- HerdPulse Complete PostgreSQL Schema
-- Three-tier architecture: Data Layer (PostgreSQL 15/16)
-- Supports multi-farm isolation, strict constraints, and NUMERIC precision for farm telemetry.

CREATE TABLE IF NOT EXISTS farms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code VARCHAR(32) UNIQUE NOT NULL,
    name VARCHAR(150) NOT NULL,
    location VARCHAR(255),
    tagline VARCHAR(255) DEFAULT 'Smart Farming. Smarter Herds.',
    status VARCHAR(20) NOT NULL DEFAULT 'ONLINE' CHECK (status IN ('ONLINE', 'OFFLINE', 'MAINTENANCE')),
    demo_mode BOOLEAN NOT NULL DEFAULT TRUE,
    notification_rules JSONB NOT NULL DEFAULT '{"vaccination_due_days": 7, "milk_missing_grace_hours": 3, "alert_on_sick_cow": true, "alert_on_missed_task": true}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    username VARCHAR(80) UNIQUE NOT NULL,
    email VARCHAR(150) UNIQUE NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    password_hash TEXT NOT NULL,
    role VARCHAR(30) NOT NULL CHECK (role IN ('FARM_ADMIN', 'FARM_WORKER', 'VETERINARIAN')),
    phone VARCHAR(30),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_farm_id ON users(farm_id);

CREATE TABLE IF NOT EXISTS shed_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    shed_code VARCHAR(32) NOT NULL,
    name VARCHAR(120) NOT NULL,
    shed_type VARCHAR(60) NOT NULL DEFAULT 'MILKING_BARN',
    capacity INTEGER NOT NULL CHECK (capacity > 0),
    cleanliness_status VARCHAR(30) NOT NULL DEFAULT 'CLEAN' CHECK (cleanliness_status IN ('CLEAN', 'NEEDS_CLEANING', 'IN_PROGRESS')),
    last_cleaned_at TIMESTAMPTZ,
    equipment_notes TEXT,
    equipment_items JSONB NOT NULL DEFAULT '[]'::jsonb,
    maintenance_records JSONB NOT NULL DEFAULT '[]'::jsonb,
    daily_checklist JSONB NOT NULL DEFAULT '[]'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_shed_farm_code UNIQUE (farm_id, shed_code)
);

CREATE INDEX IF NOT EXISTS idx_sheds_farm_id ON shed_records(farm_id);

CREATE TABLE IF NOT EXISTS cows (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    shed_id UUID REFERENCES shed_records(id) ON DELETE SET NULL,
    cow_id VARCHAR(32) NOT NULL,
    name VARCHAR(100) NOT NULL,
    breed VARCHAR(80) NOT NULL,
    date_of_birth DATE,
    age_months INTEGER CHECK (age_months IS NULL OR age_months >= 0),
    gender VARCHAR(20) NOT NULL DEFAULT 'FEMALE' CHECK (gender IN ('FEMALE', 'MALE')),
    ear_tag_number VARCHAR(64) NOT NULL,
    weight_kg NUMERIC(7, 2) CHECK (weight_kg IS NULL OR weight_kg > 0),
    purchase_date DATE,
    lactation_status VARCHAR(20) NOT NULL DEFAULT 'MILKING' CHECK (lactation_status IN ('MILKING', 'DRY')),
    health_status VARCHAR(30) NOT NULL DEFAULT 'HEALTHY' CHECK (health_status IN ('HEALTHY', 'SICK', 'UNDER_TREATMENT')),
    pregnancy_status VARCHAR(30) NOT NULL DEFAULT 'UNKNOWN' CHECK (pregnancy_status IN ('UNKNOWN', 'NOT_PREGNANT', 'PREGNANT')),
    notes TEXT,
    image_url TEXT,
    is_archived BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_cows_farm_cow_id UNIQUE (farm_id, cow_id),
    CONSTRAINT uq_cows_farm_ear_tag UNIQUE (farm_id, ear_tag_number)
);

CREATE INDEX IF NOT EXISTS idx_cows_farm_status ON cows(farm_id, is_archived, lactation_status, health_status, pregnancy_status);

CREATE TABLE IF NOT EXISTS milk_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    cow_uuid UUID NOT NULL REFERENCES cows(id) ON DELETE CASCADE,
    cow_id VARCHAR(32) NOT NULL,
    milk_date DATE NOT NULL,
    milking_session VARCHAR(20) NOT NULL CHECK (milking_session IN ('MORNING', 'EVENING')),
    quantity_liters NUMERIC(7, 2) NOT NULL CHECK (quantity_liters >= 0),
    recorded_by VARCHAR(120) NOT NULL,
    recorded_by_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    notes TEXT,
    is_valid BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_milk_cow_date_session UNIQUE (farm_id, cow_uuid, milk_date, milking_session)
);

CREATE INDEX IF NOT EXISTS idx_milk_farm_date ON milk_records(farm_id, milk_date DESC, milking_session);
CREATE INDEX IF NOT EXISTS idx_milk_cow_date ON milk_records(cow_uuid, milk_date DESC);

CREATE TABLE IF NOT EXISTS vaccination_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    cow_uuid UUID NOT NULL REFERENCES cows(id) ON DELETE CASCADE,
    cow_id VARCHAR(32) NOT NULL,
    vaccine_name VARCHAR(150) NOT NULL,
    vaccination_date DATE,
    next_due_date DATE NOT NULL,
    recommended_interval_days INTEGER CHECK (recommended_interval_days IS NULL OR recommended_interval_days > 0),
    administered_by VARCHAR(120),
    notes TEXT,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'COMPLETED', 'OVERDUE')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_vacc_farm_due ON vaccination_records(farm_id, next_due_date, status);
CREATE INDEX IF NOT EXISTS idx_vacc_cow ON vaccination_records(cow_uuid, next_due_date DESC);

CREATE TABLE IF NOT EXISTS health_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    cow_uuid UUID NOT NULL REFERENCES cows(id) ON DELETE CASCADE,
    cow_id VARCHAR(32) NOT NULL,
    observation_date DATE NOT NULL,
    symptoms TEXT NOT NULL,
    diagnosis TEXT,
    treatment TEXT,
    medications TEXT,
    veterinarian VARCHAR(120),
    follow_up_date DATE,
    severity VARCHAR(20) NOT NULL DEFAULT 'MODERATE' CHECK (severity IN ('LOW', 'MODERATE', 'HIGH', 'CRITICAL')),
    is_resolved BOOLEAN NOT NULL DEFAULT FALSE,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_health_farm_date ON health_records(farm_id, observation_date DESC, is_resolved);

CREATE TABLE IF NOT EXISTS task_schedules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    category VARCHAR(30) NOT NULL CHECK (category IN ('FEEDING', 'WATER', 'CLEANING', 'SHED')),
    task_name VARCHAR(150) NOT NULL,
    slot_label VARCHAR(40) NOT NULL,
    scheduled_time TIME NOT NULL,
    assigned_worker VARCHAR(120),
    default_quantity NUMERIC(8, 2),
    unit VARCHAR(20),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_task_schedules_farm_cat ON task_schedules(farm_id, category, is_active);

CREATE TABLE IF NOT EXISTS task_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    schedule_id UUID REFERENCES task_schedules(id) ON DELETE SET NULL,
    category VARCHAR(30) NOT NULL CHECK (category IN ('FEEDING', 'WATER', 'CLEANING', 'SHED')),
    task_name VARCHAR(150) NOT NULL,
    slot_label VARCHAR(40),
    scheduled_time TIME NOT NULL,
    task_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'COMPLETED', 'MISSED')),
    assigned_worker VARCHAR(120),
    completed_by VARCHAR(120),
    completed_at TIMESTAMPTZ,
    quantity NUMERIC(8, 2) CHECK (quantity IS NULL OR quantity >= 0),
    unit VARCHAR(20),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_task_logs_farm_date ON task_logs(farm_id, task_date DESC, category, status);

CREATE TABLE IF NOT EXISTS feed_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    task_log_id UUID REFERENCES task_logs(id) ON DELETE SET NULL,
    feed_date DATE NOT NULL,
    slot_label VARCHAR(40) NOT NULL,
    scheduled_time TIME NOT NULL,
    feed_type VARCHAR(120) NOT NULL,
    quantity_kg NUMERIC(8, 2) CHECK (quantity_kg IS NULL OR quantity_kg >= 0),
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'COMPLETED', 'MISSED')),
    completed_by VARCHAR(120),
    completed_at TIMESTAMPTZ,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_feed_farm_date ON feed_records(farm_id, feed_date DESC, status);

CREATE TABLE IF NOT EXISTS water_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    task_log_id UUID REFERENCES task_logs(id) ON DELETE SET NULL,
    water_date DATE NOT NULL,
    slot_label VARCHAR(40) NOT NULL,
    scheduled_time TIME NOT NULL,
    source VARCHAR(120) NOT NULL DEFAULT 'Main Borewell & Automatic Troughs',
    quantity_liters NUMERIC(9, 2) CHECK (quantity_liters IS NULL OR quantity_liters >= 0),
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'COMPLETED', 'MISSED')),
    completed_by VARCHAR(120),
    completed_at TIMESTAMPTZ,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_water_farm_date ON water_records(farm_id, water_date DESC, status);

CREATE TABLE IF NOT EXISTS cleaning_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    task_log_id UUID REFERENCES task_logs(id) ON DELETE SET NULL,
    shed_id UUID REFERENCES shed_records(id) ON DELETE SET NULL,
    cleaning_date DATE NOT NULL,
    session_label VARCHAR(40) NOT NULL,
    task_name VARCHAR(150) NOT NULL,
    scheduled_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'COMPLETED', 'MISSED')),
    assigned_worker VARCHAR(120),
    completed_by VARCHAR(120),
    completed_at TIMESTAMPTZ,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cleaning_farm_date ON cleaning_records(farm_id, cleaning_date DESC, status);

CREATE TABLE IF NOT EXISTS activity_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    actor_name VARCHAR(120) NOT NULL,
    module VARCHAR(50) NOT NULL,
    action VARCHAR(80) NOT NULL,
    entity_id VARCHAR(64),
    description TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_activity_farm_created ON activity_logs(farm_id, created_at DESC);
