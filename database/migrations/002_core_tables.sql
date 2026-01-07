-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Core Tables (Users, Partners, Service Areas)
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- SERVICE AREAS - Defines where AutoCare operates (pincode-based availability)
-- ============================================================================
CREATE TABLE service_areas (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    pincode VARCHAR(10) NOT NULL,
    city VARCHAR(100) NOT NULL,
    state VARCHAR(100) NOT NULL,
    area_name VARCHAR(200),
    status service_area_status NOT NULL DEFAULT 'active',
    
    -- PostGIS geometry for the service area boundary
    boundary GEOMETRY(POLYGON, 4326),
    
    -- Pricing multiplier for this area (surge pricing support)
    price_multiplier DECIMAL(3, 2) NOT NULL DEFAULT 1.00,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_service_area_pincode UNIQUE (pincode)
);

CREATE INDEX idx_service_areas_pincode ON service_areas(pincode);
CREATE INDEX idx_service_areas_status ON service_areas(status);
CREATE INDEX idx_service_areas_boundary ON service_areas USING GIST(boundary);

COMMENT ON TABLE service_areas IS 'Defines operational areas where AutoCare services are available. Used for pincode validation at user signup.';

-- ============================================================================
-- USERS TABLE - Unified table for all user types (Customer, Partner, Admin)
-- ============================================================================
CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Authentication
    phone_number VARCHAR(15) NOT NULL,
    phone_verified BOOLEAN NOT NULL DEFAULT FALSE,
    phone_verified_at TIMESTAMPTZ,
    
    -- Social auth (Google)
    google_id VARCHAR(100),
    email VARCHAR(255),
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    
    -- Auth provider tracking
    primary_auth_provider auth_provider NOT NULL DEFAULT 'phone',
    
    -- Role-based access
    role user_role NOT NULL,
    
    -- Account status
    status account_status NOT NULL DEFAULT 'pending',
    
    -- Agreement tracking
    terms_accepted BOOLEAN NOT NULL DEFAULT FALSE,
    terms_accepted_at TIMESTAMPTZ,
    terms_version VARCHAR(20),
    
    -- Timestamps
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_login_at TIMESTAMPTZ,
    
    CONSTRAINT uq_users_phone UNIQUE (phone_number),
    CONSTRAINT uq_users_google_id UNIQUE (google_id),
    CONSTRAINT uq_users_email UNIQUE (email)
);

CREATE INDEX idx_users_phone ON users(phone_number);
CREATE INDEX idx_users_role ON users(role);
CREATE INDEX idx_users_status ON users(status);
CREATE INDEX idx_users_google_id ON users(google_id) WHERE google_id IS NOT NULL;

COMMENT ON TABLE users IS 'Unified user table for customers, partners, and admins. Authentication via phone OTP or Google OAuth.';

-- ============================================================================
-- PARTNER PROFILES - Extended profile for service partners
-- ============================================================================
CREATE TABLE partner_profiles (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Personal Details
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    date_of_birth DATE NOT NULL,
    profile_image_url TEXT,
    
    -- KYC Information
    aadhar_number VARCHAR(12),  
    aadhar_front_image_url TEXT,
    aadhar_back_image_url TEXT,
    kyc_status kyc_status NOT NULL DEFAULT 'pending',
    kyc_submitted_at TIMESTAMPTZ,
    kyc_verified_at TIMESTAMPTZ,
    kyc_rejected_reason TEXT,
    kyc_verified_by UUID REFERENCES users(id),  -- Admin who verified
    
    -- Availability
    availability_status partner_availability NOT NULL DEFAULT 'offline',
    
    -- Statistics 
    total_washes_completed INTEGER NOT NULL DEFAULT 0,
    average_rating DECIMAL(2, 1) DEFAULT 0.0,
    total_ratings INTEGER NOT NULL DEFAULT 0,
    
    -- Bank Details for withdrawals
    bank_account_number VARCHAR(20),  -- Encrypted
    bank_ifsc_code VARCHAR(11),
    bank_account_holder_name VARCHAR(200),
    bank_verified BOOLEAN NOT NULL DEFAULT FALSE,
    
    -- UPI for quick payments
    upi_id VARCHAR(100),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_partner_user UNIQUE (user_id),
    CONSTRAINT chk_partner_age CHECK (date_of_birth <= CURRENT_DATE - INTERVAL '18 years')
);

CREATE INDEX idx_partner_profiles_user ON partner_profiles(user_id);
CREATE INDEX idx_partner_profiles_kyc_status ON partner_profiles(kyc_status);
CREATE INDEX idx_partner_profiles_availability ON partner_profiles(availability_status);

COMMENT ON TABLE partner_profiles IS 'Extended profile for partners/washers. Contains KYC data, bank details, and performance metrics.';

-- ============================================================================
-- PARTNER GEO-FENCING - Defines areas where partner can accept orders
-- ============================================================================
CREATE TABLE partner_geo_fences (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    partner_id UUID NOT NULL REFERENCES partner_profiles(id) ON DELETE CASCADE,
    
    -- Fence name for partner reference
    fence_name VARCHAR(100),
    
    -- PostGIS polygon defining the work area
    fence_boundary GEOMETRY(POLYGON, 4326) NOT NULL,
    
    -- Center point for quick distance calculations
    center_point GEOMETRY(POINT, 4326),
    
    -- Radius in meters (for circular fences)
    radius_meters INTEGER,
    
    -- Associated pincodes (for quick filtering)
    pincodes VARCHAR(10)[] NOT NULL DEFAULT '{}',
    
    -- Active status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_partner_geo_fences_partner ON partner_geo_fences(partner_id);
CREATE INDEX idx_partner_geo_fences_boundary ON partner_geo_fences USING GIST(fence_boundary);
CREATE INDEX idx_partner_geo_fences_center ON partner_geo_fences USING GIST(center_point);
CREATE INDEX idx_partner_geo_fences_pincodes ON partner_geo_fences USING GIN(pincodes);
CREATE INDEX idx_partner_geo_fences_active ON partner_geo_fences(is_active) WHERE is_active = TRUE;

COMMENT ON TABLE partner_geo_fences IS 'Geo-fencing areas where partners can accept and work on orders. Uses PostGIS for spatial queries.';

-- ============================================================================
-- PARTNER LOCATION TRACKING - Real-time location for order assignment
-- ============================================================================
CREATE TABLE partner_locations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    partner_id UUID NOT NULL REFERENCES partner_profiles(id) ON DELETE CASCADE,
    
    -- Current location
    location GEOMETRY(POINT, 4326) NOT NULL,
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    
    -- Location accuracy in meters
    accuracy_meters DECIMAL(6, 2),
    
    -- Heading/bearing (0-360 degrees)
    heading DECIMAL(5, 2),
    
    -- Speed in km/h
    speed_kmph DECIMAL(5, 2),
    
    -- Battery level (for monitoring)
    battery_level INTEGER,
    
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Only keep latest location per partner for quick lookup
CREATE UNIQUE INDEX idx_partner_locations_latest ON partner_locations(partner_id);
CREATE INDEX idx_partner_locations_geometry ON partner_locations USING GIST(location);
CREATE INDEX idx_partner_locations_recorded ON partner_locations(recorded_at);

COMMENT ON TABLE partner_locations IS 'Real-time location tracking for partners. Used for order assignment and proximity calculations.';

-- ============================================================================
-- PARTNER LOCATION HISTORY - Historical tracking for audit
-- ============================================================================
CREATE TABLE partner_location_history (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    partner_id UUID NOT NULL REFERENCES partner_profiles(id) ON DELETE CASCADE,
    
    location GEOMETRY(POINT, 4326) NOT NULL,
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    accuracy_meters DECIMAL(6, 2),
    
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_partner_location_history_partner ON partner_location_history(partner_id);
CREATE INDEX idx_partner_location_history_recorded ON partner_location_history(recorded_at);
CREATE INDEX idx_partner_location_history_geometry ON partner_location_history USING GIST(location);

-- Partition by month for better performance (optional, implement based on scale)
COMMENT ON TABLE partner_location_history IS 'Historical location data for partners. Used for auditing and route reconstruction.';

-- ============================================================================
-- CUSTOMER PROFILES - Extended profile for customers
-- ============================================================================
CREATE TABLE customer_profiles (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Personal Details
    full_name VARCHAR(200),
    profile_image_url TEXT,
    
    -- Default service area
    default_pincode VARCHAR(10),
    
    -- Statistics
    total_washes_ordered INTEGER NOT NULL DEFAULT 0,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_customer_user UNIQUE (user_id)
);

CREATE INDEX idx_customer_profiles_user ON customer_profiles(user_id);
CREATE INDEX idx_customer_profiles_pincode ON customer_profiles(default_pincode);

COMMENT ON TABLE customer_profiles IS 'Extended profile for customers. Contains preferences and statistics.';

-- ============================================================================
-- CUSTOMER CARS - Cars registered by customers
-- ============================================================================
CREATE TABLE customer_cars (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID NOT NULL REFERENCES customer_profiles(id) ON DELETE CASCADE,
    
    -- Car Details
    car_name VARCHAR(100) NOT NULL,  -- e.g., "My Swift", "Office Car"
    car_number VARCHAR(20) NOT NULL, -- Car number
    car_type car_type NOT NULL,
    
    -- Car make/model (optional)
    car_make VARCHAR(100),           -- e.g., "Maruti Suzuki"
    car_model VARCHAR(100),          -- e.g., "Swift"
    car_color VARCHAR(50),
    car_year INTEGER,
    
    -- Primary car flag
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    
    -- Soft delete
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_customer_cars_customer ON customer_cars(customer_id);
CREATE INDEX idx_customer_cars_active ON customer_cars(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_customer_cars_number ON customer_cars(car_number);

COMMENT ON TABLE customer_cars IS 'Cars registered by customers. Each car can have different wash orders.';

-- ============================================================================
-- CUSTOMER ADDRESSES - Saved addresses for car locations
-- ============================================================================
CREATE TABLE customer_addresses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID NOT NULL REFERENCES customer_profiles(id) ON DELETE CASCADE,
    
    -- Address Details
    address_label VARCHAR(50),       -- e.g., "Home", "Office"
    full_address TEXT NOT NULL,
    landmark VARCHAR(200),
    
    -- Location specifics
    car_location car_location NOT NULL DEFAULT 'ground_floor',
    car_location_other VARCHAR(100), -- If car_location = 'other'
    
    -- Geographic data
    pincode VARCHAR(10) NOT NULL,
    city VARCHAR(100),
    state VARCHAR(100),
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    location GEOMETRY(POINT, 4326) GENERATED ALWAYS AS (ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)) STORED,
    
    -- Primary address flag
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    
    -- Soft delete
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_customer_addresses_customer ON customer_addresses(customer_id);
CREATE INDEX idx_customer_addresses_pincode ON customer_addresses(pincode);
CREATE INDEX idx_customer_addresses_location ON customer_addresses USING GIST(location);
CREATE INDEX idx_customer_addresses_active ON customer_addresses(is_active) WHERE is_active = TRUE;

COMMENT ON TABLE customer_addresses IS 'Saved addresses where cars are parked. Includes parking level details and geo-coordinates.';

