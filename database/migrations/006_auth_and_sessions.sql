-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Authentication, Sessions, and OTP
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- OTP VERIFICATIONS - Phone/Email OTP tracking
-- ============================================================================
CREATE TABLE otp_verifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Target
    phone_number VARCHAR(15),
    email VARCHAR(255),
    
    -- OTP details
    otp_code VARCHAR(6) NOT NULL,
    otp_hash VARCHAR(255) NOT NULL,  -- Hashed OTP for security
    
    -- Purpose
    purpose VARCHAR(50) NOT NULL,  -- 'login', 'signup', 'reset', 'verify'
    
    -- Expiry and attempts
    expires_at TIMESTAMPTZ NOT NULL,
    max_attempts INTEGER NOT NULL DEFAULT 3,
    attempts_made INTEGER NOT NULL DEFAULT 0,
    
    -- Status
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    
    -- IP tracking
    request_ip INET,
    verified_ip INET,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT chk_otp_target CHECK (phone_number IS NOT NULL OR email IS NOT NULL)
);

CREATE INDEX idx_otp_phone ON otp_verifications(phone_number) WHERE phone_number IS NOT NULL;
CREATE INDEX idx_otp_email ON otp_verifications(email) WHERE email IS NOT NULL;
CREATE INDEX idx_otp_expires ON otp_verifications(expires_at);
CREATE INDEX idx_otp_created ON otp_verifications(created_at);

-- Auto-cleanup old OTPs (handled by application or cron)
COMMENT ON TABLE otp_verifications IS 'OTP tracking for phone/email verification. OTPs expire after configured time.';

-- ============================================================================
-- REFRESH TOKENS - JWT refresh token storage
-- ============================================================================
CREATE TABLE refresh_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- User
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Token details
    token_hash VARCHAR(255) NOT NULL,  -- Hashed token
    
    -- Device info
    device_id VARCHAR(100),
    device_name VARCHAR(200),
    device_type VARCHAR(50),  -- 'android', 'ios', 'web'
    app_version VARCHAR(20),
    
    -- Location
    ip_address INET,
    user_agent TEXT,
    
    -- Validity
    expires_at TIMESTAMPTZ NOT NULL,
    is_revoked BOOLEAN NOT NULL DEFAULT FALSE,
    revoked_at TIMESTAMPTZ,
    revoked_reason VARCHAR(100),
    
    -- Usage tracking
    last_used_at TIMESTAMPTZ,
    use_count INTEGER NOT NULL DEFAULT 0,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_refresh_token_hash UNIQUE (token_hash)
);

CREATE INDEX idx_refresh_tokens_user ON refresh_tokens(user_id);
CREATE INDEX idx_refresh_tokens_expires ON refresh_tokens(expires_at);
CREATE INDEX idx_refresh_tokens_device ON refresh_tokens(device_id);
CREATE INDEX idx_refresh_tokens_active ON refresh_tokens(user_id, is_revoked) WHERE is_revoked = FALSE;

COMMENT ON TABLE refresh_tokens IS 'JWT refresh tokens for maintaining sessions. Supports multiple devices per user.';

-- ============================================================================
-- USER SESSIONS - Active session tracking
-- ============================================================================
CREATE TABLE user_sessions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- User
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Refresh token link
    refresh_token_id UUID REFERENCES refresh_tokens(id) ON DELETE SET NULL,
    
    -- Session details
    session_token_hash VARCHAR(255),
    
    -- Device info
    device_id VARCHAR(100),
    device_name VARCHAR(200),
    device_type VARCHAR(50),
    os_version VARCHAR(50),
    app_version VARCHAR(20),
    
    -- Location
    ip_address INET,
    city VARCHAR(100),
    country VARCHAR(100),
    
    -- FCM token for push notifications
    fcm_token TEXT,
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    -- Timestamps
    last_active_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    logged_out_at TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_user_sessions_user ON user_sessions(user_id);
CREATE INDEX idx_user_sessions_active ON user_sessions(user_id, is_active) WHERE is_active = TRUE;
CREATE INDEX idx_user_sessions_device ON user_sessions(device_id);
CREATE INDEX idx_user_sessions_fcm ON user_sessions(fcm_token) WHERE fcm_token IS NOT NULL;

COMMENT ON TABLE user_sessions IS 'Active user sessions with device and FCM token tracking for push notifications.';

-- ============================================================================
-- LOGIN HISTORY - Audit log of all login attempts
-- ============================================================================
CREATE TABLE login_history (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- User (NULL if login failed for unknown user)
    user_id UUID REFERENCES users(id),
    
    -- Login identifier used
    phone_number VARCHAR(15),
    email VARCHAR(255),
    
    -- Auth method
    auth_provider auth_provider NOT NULL,
    
    -- Result
    is_successful BOOLEAN NOT NULL,
    failure_reason VARCHAR(100),
    
    -- Device info
    device_id VARCHAR(100),
    device_type VARCHAR(50),
    
    -- Location
    ip_address INET,
    user_agent TEXT,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_login_history_user ON login_history(user_id) WHERE user_id IS NOT NULL;
CREATE INDEX idx_login_history_phone ON login_history(phone_number) WHERE phone_number IS NOT NULL;
CREATE INDEX idx_login_history_ip ON login_history(ip_address);
CREATE INDEX idx_login_history_created ON login_history(created_at);
CREATE INDEX idx_login_history_failed ON login_history(ip_address, created_at) WHERE is_successful = FALSE;

COMMENT ON TABLE login_history IS 'Audit log of all login attempts. Used for security monitoring and rate limiting.';

