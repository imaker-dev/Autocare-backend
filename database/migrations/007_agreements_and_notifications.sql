-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Agreements, Notifications, and System Settings
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- AGREEMENTS - Terms and conditions versions
-- ============================================================================
CREATE TABLE agreements (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Agreement type
    agreement_type agreement_type NOT NULL,
    
    -- Version
    version VARCHAR(20) NOT NULL,
    
    -- Content
    title VARCHAR(200) NOT NULL,
    content TEXT NOT NULL,
    content_html TEXT,
    
    -- Summary points (for quick display)
    summary_points JSONB DEFAULT '[]',
    
    -- Applicability
    applicable_to user_role[] NOT NULL DEFAULT '{customer, partner}',
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT FALSE,
    is_mandatory BOOLEAN NOT NULL DEFAULT TRUE,
    
    -- Validity
    effective_from TIMESTAMPTZ NOT NULL,
    effective_to TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_agreement_version UNIQUE (agreement_type, version)
);

CREATE INDEX idx_agreements_type ON agreements(agreement_type);
CREATE INDEX idx_agreements_active ON agreements(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_agreements_effective ON agreements(effective_from, effective_to);

COMMENT ON TABLE agreements IS 'Version-controlled terms, privacy policies, and partner agreements. Users must accept mandatory agreements.';

-- ============================================================================
-- USER AGREEMENT ACCEPTANCES - Tracks user consent
-- ============================================================================
CREATE TABLE user_agreement_acceptances (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- User
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Agreement
    agreement_id UUID NOT NULL REFERENCES agreements(id),
    
    -- Acceptance details
    accepted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    -- Context
    ip_address INET,
    user_agent TEXT,
    device_id VARCHAR(100),
    
    -- Digital signature (optional)
    signature_hash VARCHAR(255),
    
    CONSTRAINT uq_user_agreement UNIQUE (user_id, agreement_id)
);

CREATE INDEX idx_user_agreements_user ON user_agreement_acceptances(user_id);
CREATE INDEX idx_user_agreements_agreement ON user_agreement_acceptances(agreement_id);

COMMENT ON TABLE user_agreement_acceptances IS 'Records of user consent to agreements. Immutable audit trail.';

-- ============================================================================
-- NOTIFICATIONS - Push and in-app notifications
-- ============================================================================
CREATE TABLE notifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Recipient
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Notification details
    notification_type notification_type NOT NULL,
    title VARCHAR(200) NOT NULL,
    body TEXT NOT NULL,
    
    -- Additional data payload
    data JSONB DEFAULT '{}',
    
    -- Related entities
    order_id UUID REFERENCES orders(id),
    wash_instance_id UUID REFERENCES wash_instances(id),
    
    -- Image/icon
    image_url TEXT,
    
    -- Deep link
    action_url VARCHAR(500),
    
    -- Status
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    
    -- Push notification status
    push_sent BOOLEAN NOT NULL DEFAULT FALSE,
    push_sent_at TIMESTAMPTZ,
    push_delivered BOOLEAN,
    push_clicked BOOLEAN,
    
    -- Expiry
    expires_at TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notifications_user ON notifications(user_id);
CREATE INDEX idx_notifications_type ON notifications(notification_type);
CREATE INDEX idx_notifications_unread ON notifications(user_id, is_read) WHERE is_read = FALSE;
CREATE INDEX idx_notifications_created ON notifications(created_at);
CREATE INDEX idx_notifications_order ON notifications(order_id) WHERE order_id IS NOT NULL;

COMMENT ON TABLE notifications IS 'Push and in-app notifications for users and partners.';

-- ============================================================================
-- NOTIFICATION PREFERENCES - User notification settings
-- ============================================================================
CREATE TABLE notification_preferences (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Channel preferences
    push_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    sms_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    email_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    
    -- Type preferences (JSONB for flexibility)
    type_preferences JSONB NOT NULL DEFAULT '{
        "order_updates": true,
        "payment_alerts": true,
        "promotions": true,
        "reminders": true
    }',
    
    -- Quiet hours
    quiet_hours_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    quiet_hours_start TIME,
    quiet_hours_end TIME,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_notification_prefs_user UNIQUE (user_id)
);

CREATE INDEX idx_notification_prefs_user ON notification_preferences(user_id);

COMMENT ON TABLE notification_preferences IS 'User preferences for notification channels and types.';

-- ============================================================================
-- SYSTEM SETTINGS - Application configuration
-- ============================================================================
CREATE TABLE system_settings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Setting key (namespaced)
    setting_key VARCHAR(100) NOT NULL,
    
    -- Value (stored as JSONB for flexibility)
    setting_value JSONB NOT NULL,
    
    -- Description
    description TEXT,
    
    -- Grouping
    category VARCHAR(50) NOT NULL DEFAULT 'general',
    
    -- Editability
    is_editable BOOLEAN NOT NULL DEFAULT TRUE,
    
    -- Last modified
    modified_by UUID REFERENCES users(id),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_system_settings_key UNIQUE (setting_key)
);

CREATE INDEX idx_system_settings_category ON system_settings(category);
CREATE INDEX idx_system_settings_key ON system_settings(setting_key);

COMMENT ON TABLE system_settings IS 'Application-wide configuration settings. Stored as key-value pairs.';

-- ============================================================================
-- PROMOTIONAL CODES - Discount codes and offers
-- ============================================================================
CREATE TABLE promo_codes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Code
    code VARCHAR(50) NOT NULL,
    
    -- Description
    title VARCHAR(200) NOT NULL,
    description TEXT,
    
    -- Discount type
    discount_type VARCHAR(20) NOT NULL,  -- 'percentage', 'fixed'
    discount_value INTEGER NOT NULL,      -- Percentage or fixed amount in paise
    max_discount_paise INTEGER,           -- Cap for percentage discounts
    
    -- Minimum order value
    min_order_paise INTEGER NOT NULL DEFAULT 0,
    
    -- Usage limits
    max_uses INTEGER,
    max_uses_per_user INTEGER NOT NULL DEFAULT 1,
    current_uses INTEGER NOT NULL DEFAULT 0,
    
    -- Validity
    valid_from TIMESTAMPTZ NOT NULL,
    valid_to TIMESTAMPTZ NOT NULL,
    
    -- Targeting
    applicable_packages UUID[],           -- Specific packages, NULL = all
    applicable_car_types car_type[],      -- Specific car types, NULL = all
    first_order_only BOOLEAN NOT NULL DEFAULT FALSE,
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_promo_code UNIQUE (code),
    CONSTRAINT chk_promo_discount CHECK (discount_value > 0)
);

CREATE INDEX idx_promo_codes_code ON promo_codes(code);
CREATE INDEX idx_promo_codes_active ON promo_codes(is_active, valid_from, valid_to) WHERE is_active = TRUE;

COMMENT ON TABLE promo_codes IS 'Promotional discount codes with usage limits and targeting options.';

-- ============================================================================
-- PROMO CODE USAGE - Tracks code redemptions
-- ============================================================================
CREATE TABLE promo_code_usage (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    promo_code_id UUID NOT NULL REFERENCES promo_codes(id),
    user_id UUID NOT NULL REFERENCES users(id),
    order_id UUID NOT NULL REFERENCES orders(id),
    
    -- Discount applied
    discount_paise INTEGER NOT NULL,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_promo_usage UNIQUE (promo_code_id, order_id)
);

CREATE INDEX idx_promo_usage_code ON promo_code_usage(promo_code_id);
CREATE INDEX idx_promo_usage_user ON promo_code_usage(user_id);
CREATE INDEX idx_promo_usage_order ON promo_code_usage(order_id);

COMMENT ON TABLE promo_code_usage IS 'Tracks promotional code redemptions per user per order.';

