-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Orders and Wash Instances
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- ORDERS - Main order table 
-- ============================================================================
CREATE TABLE orders (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Order number for display
    order_number VARCHAR(20) NOT NULL,
    
    -- Customer details
    customer_id UUID NOT NULL REFERENCES customer_profiles(id),
    car_id UUID NOT NULL REFERENCES customer_cars(id),
    address_id UUID NOT NULL REFERENCES customer_addresses(id),
    
    -- Package details (snapshot at order time)
    package_id UUID NOT NULL REFERENCES wash_packages(id),
    package_name VARCHAR(100) NOT NULL,
    car_type car_type NOT NULL,
    
    -- Scheduling
    schedule_type schedule_type NOT NULL,
    time_slot_id UUID NOT NULL REFERENCES time_slots(id),
    
    -- Date range
    start_date DATE NOT NULL,
    end_date DATE,  -- NULL for single wash
    
    -- For weekly schedules
    wash_days INTEGER[],  -- 0=Sunday, 1=Monday, etc.
    
    -- Pricing snapshot (at order time, in paise)
    unit_price_paise INTEGER NOT NULL,
    gst_percent DECIMAL(5, 2) NOT NULL,
    gst_amount_paise INTEGER NOT NULL,
    total_price_per_wash_paise INTEGER NOT NULL,
    
    -- Estimated totals
    estimated_wash_count INTEGER NOT NULL DEFAULT 1,
    estimated_total_paise INTEGER NOT NULL,
    
    -- Actuals (updated as washes complete)
    completed_wash_count INTEGER NOT NULL DEFAULT 0,
    total_charged_paise INTEGER NOT NULL DEFAULT 0,
    
    -- Order status
    status order_status NOT NULL DEFAULT 'pending',
    
    -- Cancellation details
    cancelled_at TIMESTAMPTZ,
    cancelled_by UUID REFERENCES users(id),
    cancellation_reason TEXT,
    
    -- Location snapshot
    wash_latitude DECIMAL(10, 8) NOT NULL,
    wash_longitude DECIMAL(11, 8) NOT NULL,
    wash_location GEOMETRY(POINT, 4326) GENERATED ALWAYS AS (ST_SetSRID(ST_MakePoint(wash_longitude, wash_latitude), 4326)) STORED,
    wash_address TEXT NOT NULL,
    wash_pincode VARCHAR(10) NOT NULL,
    wash_car_location car_location NOT NULL,
    
    -- Metadata
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_orders_number UNIQUE (order_number)
);

CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_car ON orders(car_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_orders_dates ON orders(start_date, end_date);
CREATE INDEX idx_orders_location ON orders USING GIST(wash_location);
CREATE INDEX idx_orders_pincode ON orders(wash_pincode);
CREATE INDEX idx_orders_created ON orders(created_at);
CREATE INDEX idx_orders_number ON orders(order_number);

COMMENT ON TABLE orders IS 'Main orders table. Represents a wash subscription (single or recurring). Each order generates wash_instances.';

-- ============================================================================
-- WASH INSTANCES - Individual wash occurrences from an order
-- ============================================================================
CREATE TABLE wash_instances (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Instance number for display
    instance_number VARCHAR(30) NOT NULL,
    
    -- Parent order
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    
    -- Scheduled date and time
    scheduled_date DATE NOT NULL,
    time_slot_id UUID NOT NULL REFERENCES time_slots(id),
    
    -- Assigned partner (NULL until accepted)
    partner_id UUID REFERENCES partner_profiles(id),
    assigned_at TIMESTAMPTZ,
    
    -- Status tracking
    status wash_instance_status NOT NULL DEFAULT 'scheduled',
    
    -- Timeline tracking
    opened_at TIMESTAMPTZ,           -- When made available for partners
    partner_reached_at TIMESTAMPTZ,  -- Partner at car location
    wash_started_at TIMESTAMPTZ,     -- Before photo taken
    wash_completed_at TIMESTAMPTZ,   -- After photo taken
    
    -- Location verification
    partner_reach_latitude DECIMAL(10, 8),
    partner_reach_longitude DECIMAL(11, 8),
    partner_reach_location GEOMETRY(POINT, 4326),
    
    -- Pricing (snapshot from order)
    price_paise INTEGER NOT NULL,
    gst_paise INTEGER NOT NULL,
    total_paise INTEGER NOT NULL,
    partner_earning_paise INTEGER NOT NULL,
    
    -- Payment tracking
    customer_charged BOOLEAN NOT NULL DEFAULT FALSE,
    customer_charged_at TIMESTAMPTZ,
    wallet_txn_id UUID,  -- Reference to wallet transaction
    
    -- Partner earning tracking
    earning_credited BOOLEAN NOT NULL DEFAULT FALSE,
    earning_credited_at TIMESTAMPTZ,
    earning_id UUID,  -- Reference to partner_earnings
    
    -- Skip/cancel reason
    skip_reason TEXT,
    
    -- Rating (after completion)
    customer_rating INTEGER,
    customer_review TEXT,
    rated_at TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_wash_instance_number UNIQUE (instance_number),
    CONSTRAINT chk_wash_rating CHECK (customer_rating IS NULL OR (customer_rating >= 1 AND customer_rating <= 5))
);

CREATE INDEX idx_wash_instances_order ON wash_instances(order_id);
CREATE INDEX idx_wash_instances_partner ON wash_instances(partner_id);
CREATE INDEX idx_wash_instances_date ON wash_instances(scheduled_date);
CREATE INDEX idx_wash_instances_status ON wash_instances(status);
CREATE INDEX idx_wash_instances_open ON wash_instances(status, scheduled_date) WHERE status = 'open';
CREATE INDEX idx_wash_instances_assigned ON wash_instances(partner_id, scheduled_date) WHERE status = 'assigned';

COMMENT ON TABLE wash_instances IS 'Individual wash occurrences. Each order generates one or more instances based on schedule. Partners accept and complete these.';

-- ============================================================================
-- WASH PHOTOS - Before and after photos for each wash
-- ============================================================================
CREATE TABLE wash_photos (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Parent wash instance
    wash_instance_id UUID NOT NULL REFERENCES wash_instances(id) ON DELETE CASCADE,
    
    -- Partner who took the photo
    partner_id UUID NOT NULL REFERENCES partner_profiles(id),
    
    -- Photo type
    photo_type photo_type NOT NULL,
    
    -- Photo URL (S3 or similar)
    photo_url TEXT NOT NULL,
    thumbnail_url TEXT,
    
    -- Photo metadata
    file_size_bytes INTEGER,
    mime_type VARCHAR(50),
    
    -- Location where photo was taken (for verification)
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    location GEOMETRY(POINT, 4326) GENERATED ALWAYS AS (ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)) STORED,
    
    -- Device metadata
    device_info JSONB,
    
    taken_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_wash_photos UNIQUE (wash_instance_id, photo_type)
);

CREATE INDEX idx_wash_photos_instance ON wash_photos(wash_instance_id);
CREATE INDEX idx_wash_photos_partner ON wash_photos(partner_id);
CREATE INDEX idx_wash_photos_type ON wash_photos(photo_type);

COMMENT ON TABLE wash_photos IS 'Before and after wash photos uploaded by partners. Includes geo-location for audit verification.';

-- ============================================================================
-- ORDER ASSIGNMENTS LOG - Tracks all assignment attempts
-- ============================================================================
CREATE TABLE order_assignment_log (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    wash_instance_id UUID NOT NULL REFERENCES wash_instances(id) ON DELETE CASCADE,
    partner_id UUID NOT NULL REFERENCES partner_profiles(id),
    
    -- Assignment action
    action VARCHAR(20) NOT NULL,  -- 'offered', 'accepted', 'rejected', 'timeout', 'cancelled'
    
    -- Reason for rejection/timeout
    reason TEXT,
    
    -- Distance from partner to wash location at time of action
    distance_meters DECIMAL(10, 2),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_order_assignment_log_instance ON order_assignment_log(wash_instance_id);
CREATE INDEX idx_order_assignment_log_partner ON order_assignment_log(partner_id);
CREATE INDEX idx_order_assignment_log_action ON order_assignment_log(action);

COMMENT ON TABLE order_assignment_log IS 'Audit log for all order assignment attempts. Tracks offers, accepts, rejects, and timeouts.';

