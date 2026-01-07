-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Audit Logs and System Monitoring
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- AUDIT LOG - General audit trail for critical operations
-- ============================================================================
CREATE TABLE audit_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Actor
    user_id UUID REFERENCES users(id),
    user_role user_role,
    
    -- Action details
    action VARCHAR(100) NOT NULL,
    entity_type VARCHAR(50) NOT NULL,
    entity_id UUID,
    
    -- Change tracking
    old_values JSONB,
    new_values JSONB,
    
    -- Context
    description TEXT,
    
    -- Request metadata
    ip_address INET,
    user_agent TEXT,
    request_id VARCHAR(100),
    
    -- Geolocation at time of action
    latitude DECIMAL(10, 8),
    longitude DECIMAL(11, 8),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_logs_user ON audit_logs(user_id) WHERE user_id IS NOT NULL;
CREATE INDEX idx_audit_logs_action ON audit_logs(action);
CREATE INDEX idx_audit_logs_entity ON audit_logs(entity_type, entity_id);
CREATE INDEX idx_audit_logs_created ON audit_logs(created_at);

-- Partition by month for large-scale deployments
COMMENT ON TABLE audit_logs IS 'Immutable audit trail for all critical operations. Used for compliance and debugging.';

-- ============================================================================
-- WASH TIMELINE - Detailed timeline for each wash instance
-- ============================================================================
CREATE TABLE wash_timeline (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    wash_instance_id UUID NOT NULL REFERENCES wash_instances(id) ON DELETE CASCADE,
    
    -- Event details
    event_type VARCHAR(50) NOT NULL,
    event_description TEXT,
    
    -- Actor
    actor_user_id UUID REFERENCES users(id),
    actor_type VARCHAR(20),  -- 'customer', 'partner', 'system', 'admin'
    
    -- Location at event time
    latitude DECIMAL(10, 8),
    longitude DECIMAL(11, 8),
    location GEOMETRY(POINT, 4326),
    
    -- Additional data
    metadata JSONB DEFAULT '{}',
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_wash_timeline_instance ON wash_timeline(wash_instance_id);
CREATE INDEX idx_wash_timeline_event ON wash_timeline(event_type);
CREATE INDEX idx_wash_timeline_created ON wash_timeline(created_at);

COMMENT ON TABLE wash_timeline IS 'Detailed event timeline for each wash. Tracks all status changes and actions with geo-location.';

-- ============================================================================
-- API REQUEST LOGS - API usage tracking
-- ============================================================================
CREATE TABLE api_request_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Request details
    request_id VARCHAR(100) NOT NULL,
    method VARCHAR(10) NOT NULL,
    path VARCHAR(500) NOT NULL,
    
    -- User
    user_id UUID REFERENCES users(id),
    
    -- Request metadata
    ip_address INET,
    user_agent TEXT,
    
    -- Timing
    request_timestamp TIMESTAMPTZ NOT NULL,
    response_timestamp TIMESTAMPTZ,
    duration_ms INTEGER,
    
    -- Response
    status_code INTEGER,
    
    -- Error tracking
    error_code VARCHAR(50),
    error_message TEXT,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_api_logs_request_id ON api_request_logs(request_id);
CREATE INDEX idx_api_logs_user ON api_request_logs(user_id) WHERE user_id IS NOT NULL;
CREATE INDEX idx_api_logs_path ON api_request_logs(path);
CREATE INDEX idx_api_logs_timestamp ON api_request_logs(request_timestamp);
CREATE INDEX idx_api_logs_errors ON api_request_logs(status_code) WHERE status_code >= 400;

COMMENT ON TABLE api_request_logs IS 'API request logging for monitoring and debugging. Consider external logging for high-volume.';

-- ============================================================================
-- PAYMENT GATEWAY LOGS - External payment API interactions
-- ============================================================================
CREATE TABLE payment_gateway_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Gateway info
    gateway VARCHAR(50) NOT NULL,
    gateway_order_id VARCHAR(100),
    gateway_payment_id VARCHAR(100),
    
    -- Request details
    request_type VARCHAR(50) NOT NULL,  -- 'create_order', 'verify_payment', 'refund', etc.
    request_payload JSONB,
    
    -- Response details
    response_status INTEGER,
    response_payload JSONB,
    
    -- Error tracking
    is_error BOOLEAN NOT NULL DEFAULT FALSE,
    error_code VARCHAR(50),
    error_message TEXT,
    
    -- Timing
    request_at TIMESTAMPTZ NOT NULL,
    response_at TIMESTAMPTZ,
    duration_ms INTEGER,
    
    -- Related entities
    wallet_txn_id UUID REFERENCES wallet_transactions(id),
    user_id UUID REFERENCES users(id),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_pg_logs_gateway ON payment_gateway_logs(gateway);
CREATE INDEX idx_pg_logs_order ON payment_gateway_logs(gateway_order_id) WHERE gateway_order_id IS NOT NULL;
CREATE INDEX idx_pg_logs_payment ON payment_gateway_logs(gateway_payment_id) WHERE gateway_payment_id IS NOT NULL;
CREATE INDEX idx_pg_logs_errors ON payment_gateway_logs(is_error) WHERE is_error = TRUE;
CREATE INDEX idx_pg_logs_created ON payment_gateway_logs(created_at);

COMMENT ON TABLE payment_gateway_logs IS 'Logs all payment gateway API interactions for debugging and reconciliation.';

-- ============================================================================
-- SUPPORT TICKETS - Customer/Partner support requests
-- ============================================================================
CREATE TABLE support_tickets (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Ticket number
    ticket_number VARCHAR(20) NOT NULL,
    
    -- Requester
    user_id UUID NOT NULL REFERENCES users(id),
    
    -- Related entities
    order_id UUID REFERENCES orders(id),
    wash_instance_id UUID REFERENCES wash_instances(id),
    
    -- Ticket details
    category VARCHAR(50) NOT NULL,
    subject VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    
    -- Priority
    priority VARCHAR(20) NOT NULL DEFAULT 'medium',  -- 'low', 'medium', 'high', 'urgent'
    
    -- Status
    status VARCHAR(20) NOT NULL DEFAULT 'open',  -- 'open', 'in_progress', 'resolved', 'closed'
    
    -- Assignment
    assigned_to UUID REFERENCES users(id),
    assigned_at TIMESTAMPTZ,
    
    -- Resolution
    resolution TEXT,
    resolved_at TIMESTAMPTZ,
    resolved_by UUID REFERENCES users(id),
    
    -- Feedback
    satisfaction_rating INTEGER,
    feedback TEXT,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_ticket_number UNIQUE (ticket_number),
    CONSTRAINT chk_satisfaction CHECK (satisfaction_rating IS NULL OR (satisfaction_rating >= 1 AND satisfaction_rating <= 5))
);

CREATE INDEX idx_support_tickets_user ON support_tickets(user_id);
CREATE INDEX idx_support_tickets_status ON support_tickets(status);
CREATE INDEX idx_support_tickets_assigned ON support_tickets(assigned_to) WHERE assigned_to IS NOT NULL;
CREATE INDEX idx_support_tickets_order ON support_tickets(order_id) WHERE order_id IS NOT NULL;

COMMENT ON TABLE support_tickets IS 'Customer and partner support tickets with assignment and resolution tracking.';

-- ============================================================================
-- SUPPORT TICKET MESSAGES - Conversation thread
-- ============================================================================
CREATE TABLE support_ticket_messages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    ticket_id UUID NOT NULL REFERENCES support_tickets(id) ON DELETE CASCADE,
    
    -- Sender
    sender_id UUID NOT NULL REFERENCES users(id),
    sender_type VARCHAR(20) NOT NULL,  -- 'customer', 'partner', 'support', 'system'
    
    -- Message
    message TEXT NOT NULL,
    
    -- Attachments
    attachments JSONB DEFAULT '[]',
    
    -- Status
    is_internal BOOLEAN NOT NULL DEFAULT FALSE,  -- Internal notes not visible to user
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_ticket_messages_ticket ON support_ticket_messages(ticket_id);
CREATE INDEX idx_ticket_messages_sender ON support_ticket_messages(sender_id);
CREATE INDEX idx_ticket_messages_created ON support_ticket_messages(created_at);

COMMENT ON TABLE support_ticket_messages IS 'Conversation thread for support tickets.';

-- ============================================================================
-- DISPUTES - Order/payment disputes
-- ============================================================================
CREATE TABLE disputes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Dispute reference
    dispute_reference VARCHAR(20) NOT NULL,
    
    -- Related entities
    wash_instance_id UUID NOT NULL REFERENCES wash_instances(id),
    order_id UUID NOT NULL REFERENCES orders(id),
    
    -- Parties
    raised_by_user_id UUID NOT NULL REFERENCES users(id),
    raised_against_user_id UUID REFERENCES users(id),
    
    -- Dispute details
    dispute_type VARCHAR(50) NOT NULL,  -- 'quality', 'incomplete', 'damage', 'no_show', 'payment'
    description TEXT NOT NULL,
    evidence_urls TEXT[],
    
    -- Status
    status VARCHAR(20) NOT NULL DEFAULT 'open',  -- 'open', 'investigating', 'resolved', 'escalated'
    
    -- Resolution
    resolution_type VARCHAR(50),  -- 'refund_full', 'refund_partial', 'redo', 'dismissed', 'penalty'
    resolution_notes TEXT,
    refund_amount_paise INTEGER,
    
    -- Assignment
    assigned_to UUID REFERENCES users(id),
    
    -- Timestamps
    resolved_at TIMESTAMPTZ,
    resolved_by UUID REFERENCES users(id),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_dispute_reference UNIQUE (dispute_reference)
);

CREATE INDEX idx_disputes_wash ON disputes(wash_instance_id);
CREATE INDEX idx_disputes_order ON disputes(order_id);
CREATE INDEX idx_disputes_raised_by ON disputes(raised_by_user_id);
CREATE INDEX idx_disputes_status ON disputes(status);

COMMENT ON TABLE disputes IS 'Order and payment disputes with resolution tracking. Can trigger refunds or partner penalties.';

