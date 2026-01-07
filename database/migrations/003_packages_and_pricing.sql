-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Packages and Pricing
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- WASH PACKAGES - Defines available wash packages
-- ============================================================================
CREATE TABLE wash_packages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Package identification
    package_code VARCHAR(50) NOT NULL,
    package_name VARCHAR(100) NOT NULL,
    package_description TEXT,
    
    -- Category: Basic or Premium
    category package_category NOT NULL,
    
    -- Wash type
    wash_type wash_type NOT NULL,
    
    -- Features included (JSONB for flexibility)
    features JSONB NOT NULL DEFAULT '[]',
    -- Example: ["exterior_wash", "interior_cleaning", "polish", "vacuum", "tire_shine"]
    
    -- Display order
    display_order INTEGER NOT NULL DEFAULT 0,
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_wash_packages_code UNIQUE (package_code)
);

CREATE INDEX idx_wash_packages_category ON wash_packages(category);
CREATE INDEX idx_wash_packages_active ON wash_packages(is_active) WHERE is_active = TRUE;

COMMENT ON TABLE wash_packages IS 'Defines wash packages: Basic (Exterior, Interior, Exterior+Interior+Polish) and Premium (Full service with vacuum and tire shine).';

-- ============================================================================
-- PACKAGE PRICING - Price per car type per package
-- ============================================================================
CREATE TABLE package_pricing (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    package_id UUID NOT NULL REFERENCES wash_packages(id) ON DELETE CASCADE,
    
    -- Car type specific pricing
    car_type car_type NOT NULL,
    
    -- Pricing in INR (stored as paise for precision)
    base_price_paise INTEGER NOT NULL,
    
    -- Partner earning percentage (typically 70-80%)
    partner_earning_percent DECIMAL(5, 2) NOT NULL DEFAULT 70.00,
    
    -- GST percentage
    gst_percent DECIMAL(5, 2) NOT NULL DEFAULT 18.00,
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    -- Effective dates for pricing changes
    effective_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    effective_to TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_package_pricing UNIQUE (package_id, car_type, effective_from)
);

CREATE INDEX idx_package_pricing_package ON package_pricing(package_id);
CREATE INDEX idx_package_pricing_car_type ON package_pricing(car_type);
CREATE INDEX idx_package_pricing_active ON package_pricing(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_package_pricing_effective ON package_pricing(effective_from, effective_to);

COMMENT ON TABLE package_pricing IS 'Pricing for each package by car type. Prices in paise for precision. Supports time-based pricing changes.';

-- ============================================================================
-- TIME SLOTS - Available time slots for bookings
-- ============================================================================
CREATE TABLE time_slots (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Slot identification
    slot_code VARCHAR(20) NOT NULL,
    slot_name VARCHAR(50) NOT NULL,
    
    -- Slot type
    slot_type time_slot_type NOT NULL,
    
    -- Time range (24-hour format)
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    
    -- Display order
    display_order INTEGER NOT NULL DEFAULT 0,
    
    -- Capacity per slot per area (max orders)
    default_capacity INTEGER NOT NULL DEFAULT 10,
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_time_slots_code UNIQUE (slot_code),
    CONSTRAINT chk_time_slots_range CHECK (start_time < end_time)
);

COMMENT ON TABLE time_slots IS 'Available time slots: Early morning (before 8 AM) and hourly slots throughout the day.';

-- ============================================================================
-- SLOT CAPACITY - Capacity management per area per date
-- ============================================================================
CREATE TABLE slot_capacity (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    time_slot_id UUID NOT NULL REFERENCES time_slots(id) ON DELETE CASCADE,
    service_area_id UUID NOT NULL REFERENCES service_areas(id) ON DELETE CASCADE,
    
    -- Date for this capacity
    slot_date DATE NOT NULL,
    
    -- Capacity management
    total_capacity INTEGER NOT NULL,
    booked_count INTEGER NOT NULL DEFAULT 0,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_slot_capacity UNIQUE (time_slot_id, service_area_id, slot_date),
    CONSTRAINT chk_slot_capacity_booked CHECK (booked_count <= total_capacity)
);

CREATE INDEX idx_slot_capacity_date ON slot_capacity(slot_date);
CREATE INDEX idx_slot_capacity_slot ON slot_capacity(time_slot_id);
CREATE INDEX idx_slot_capacity_area ON slot_capacity(service_area_id);

COMMENT ON TABLE slot_capacity IS 'Tracks slot availability per service area per date. Prevents overbooking.';

