-- Core Service Initial Schema
CREATE SCHEMA IF NOT EXISTS core;

-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Users
CREATE TABLE core.users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    phone VARCHAR(15) UNIQUE NOT NULL,
    email VARCHAR(255) UNIQUE,
    password_hash TEXT,
    full_name VARCHAR(255),
    date_of_birth DATE,
    gender VARCHAR(20),
    blood_group VARCHAR(5),
    allergies TEXT[],
    chronic_conditions TEXT[],
    current_medications TEXT[],
    abha_id VARCHAR(50),
    abha_address VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_active BOOLEAN DEFAULT true,
    deleted_at TIMESTAMPTZ
);

-- Family Members
CREATE TABLE core.family_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES core.users(id) ON DELETE CASCADE,
    full_name VARCHAR(255) NOT NULL,
    relation VARCHAR(50),
    date_of_birth DATE,
    gender VARCHAR(20),
    blood_group VARCHAR(5),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_family_members_user ON core.family_members(user_id);

-- Specialties
CREATE TABLE core.specialties (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(100) UNIQUE NOT NULL,
    display_order INT DEFAULT 0
);

-- Doctors
CREATE TABLE core.doctors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID UNIQUE REFERENCES core.users(id) ON DELETE SET NULL,
    full_name VARCHAR(255) NOT NULL,
    medical_reg_no VARCHAR(100) NOT NULL,
    state_medical_council VARCHAR(100),
    qualifications TEXT[],
    specialties UUID[] NOT NULL,
    experience_years INT,
    consultation_fee DECIMAL(10,2) NOT NULL,
    languages VARCHAR(100)[],
    about TEXT,
    is_verified BOOLEAN DEFAULT false,
    verification_status VARCHAR(20) DEFAULT 'PENDING',
    kyc_documents JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_doctors_specialties ON core.doctors USING GIN(specialties);

-- Doctor Availability Slots
CREATE TABLE core.doctor_slots (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    doctor_id UUID NOT NULL REFERENCES core.doctors(id) ON DELETE CASCADE,
    start_time TIMESTAMPTZ NOT NULL,
    end_time TIMESTAMPTZ NOT NULL,
    slot_status VARCHAR(20) NOT NULL DEFAULT 'AVAILABLE',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_slot_status CHECK (slot_status IN ('AVAILABLE','HELD','BOOKED','BLOCKED')),
    CONSTRAINT chk_slot_time CHECK (end_time > start_time),
    UNIQUE(doctor_id, start_time, end_time)
);

CREATE INDEX idx_slots_doctor_time ON core.doctor_slots(doctor_id, start_time);
CREATE INDEX idx_slots_status ON core.doctor_slots(slot_status) WHERE slot_status = 'AVAILABLE';

-- Appointments
CREATE TABLE core.appointments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_user_id UUID NOT NULL REFERENCES core.users(id),
    doctor_id UUID NOT NULL REFERENCES core.doctors(id),
    slot_id UUID NOT NULL REFERENCES core.doctor_slots(id),
    appointment_time TIMESTAMPTZ NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING_PAYMENT',
    payment_id UUID,
    consultation_type VARCHAR(20) NOT NULL DEFAULT 'VIDEO',
    symptoms TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    cancelled_by VARCHAR(20),
    cancellation_reason TEXT,
    CONSTRAINT chk_appointment_status CHECK (status IN ('PENDING_PAYMENT','CONFIRMED','IN_PROGRESS','COMPLETED','CANCELLED','NO_SHOW','RESCHEDULED')),
    CONSTRAINT chk_consultation_type CHECK (consultation_type IN ('VIDEO','AUDIO','CHAT'))
);

CREATE INDEX idx_appointments_patient ON core.appointments(patient_user_id, status);
CREATE INDEX idx_appointments_doctor ON core.appointments(doctor_id, appointment_time);
CREATE INDEX idx_appointments_slot ON core.appointments(slot_id);

-- Consultations
CREATE TABLE core.consultations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    appointment_id UUID NOT NULL REFERENCES core.appointments(id) ON DELETE CASCADE,
    video_session_id VARCHAR(255),
    video_token TEXT,
    chat_room_id VARCHAR(255),
    started_at TIMESTAMPTZ,
    ended_at TIMESTAMPTZ,
    doctor_notes TEXT,
    status VARCHAR(20) DEFAULT 'NOT_STARTED',
    recording_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_consultation_status CHECK (status IN ('NOT_STARTED','IN_PROGRESS','COMPLETED','FAILED'))
);

CREATE INDEX idx_consultations_appointment ON core.consultations(appointment_id);

-- Prescriptions
CREATE TABLE core.prescriptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    consultation_id UUID REFERENCES core.consultations(id) ON DELETE SET NULL,
    doctor_id UUID NOT NULL REFERENCES core.doctors(id),
    patient_user_id UUID NOT NULL REFERENCES core.users(id),
    prescription_date TIMESTAMPTZ NOT NULL DEFAULT now(),
    status VARCHAR(20) DEFAULT 'ACTIVE',
    digital_signature TEXT,
    pdf_s3_key TEXT,
    fhir_resource JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_prescription_status CHECK (status IN ('ACTIVE','EXPIRED','CANCELLED'))
);

CREATE INDEX idx_prescriptions_patient ON core.prescriptions(patient_user_id, prescription_date DESC);
CREATE INDEX idx_prescriptions_doctor ON core.prescriptions(doctor_id, prescription_date DESC);
CREATE INDEX idx_prescriptions_fhir ON core.prescriptions USING GIN(fhir_resource);

-- Prescription Items
CREATE TABLE core.prescription_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    prescription_id UUID NOT NULL REFERENCES core.prescriptions(id) ON DELETE CASCADE,
    medicine_name VARCHAR(255) NOT NULL,
    dosage VARCHAR(100),
    frequency VARCHAR(100),
    duration VARCHAR(100),
    instructions TEXT,
    quantity INT
);

CREATE INDEX idx_prescription_items_rx ON core.prescription_items(prescription_id);

-- Consent Records
CREATE TABLE core.consents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES core.users(id) ON DELETE CASCADE,
    purpose VARCHAR(255) NOT NULL,
    consent_version VARCHAR(20) NOT NULL,
    consent_token VARCHAR(255),
    granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ,
    ip_address INET,
    user_agent TEXT,
    is_active BOOLEAN DEFAULT true
);

CREATE INDEX idx_consents_user ON core.consents(user_id, purpose, is_active);

-- Refresh Tokens
CREATE TABLE core.refresh_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES core.users(id) ON DELETE CASCADE,
    token_hash VARCHAR(255) UNIQUE NOT NULL,
    family_id UUID NOT NULL,
    is_revoked BOOLEAN DEFAULT false,
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at TIMESTAMPTZ
);

CREATE INDEX idx_refresh_tokens_user ON core.refresh_tokens(user_id);
CREATE INDEX idx_refresh_tokens_family ON core.refresh_tokens(family_id);

-- Outbox
CREATE TABLE core.outbox (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    aggregate_type VARCHAR(255) NOT NULL,
    aggregate_id UUID NOT NULL,
    event_type VARCHAR(255) NOT NULL,
    payload JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    processed_at TIMESTAMPTZ,
    status VARCHAR(20) DEFAULT 'PENDING',
    retry_count INT DEFAULT 0,
    CONSTRAINT chk_outbox_status CHECK (status IN ('PENDING','PROCESSED','FAILED'))
);

CREATE INDEX idx_outbox_status_created ON core.outbox(status, created_at)
    WHERE status = 'PENDING';

-- Processed Events (idempotency for consumers)
CREATE TABLE core.processed_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    event_id VARCHAR(255) UNIQUE NOT NULL,
    consumer_name VARCHAR(255) NOT NULL,
    processed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(event_id, consumer_name)
);

-- Audit Logs (PHI access)
CREATE TABLE core.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_user_id UUID,
    actor_role VARCHAR(50),
    action VARCHAR(100) NOT NULL,
    resource_type VARCHAR(100),
    resource_id UUID,
    patient_user_id UUID,
    metadata JSONB,
    ip_address INET,
    user_agent TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_audit_logs_patient ON core.audit_logs(patient_user_id, created_at DESC);
CREATE INDEX idx_audit_logs_actor ON core.audit_logs(actor_user_id, created_at DESC);