-- =====================================================================
-- VICMS: Vehicle Insurance Claim Management System
-- 01_schema.sql  (Phase 6: DDL)   Target: PostgreSQL 14+
-- Run order: 01_schema.sql -> 02_sample_data.sql
-- Safe to re-run: it drops everything it creates first.
-- =====================================================================

DROP TABLE IF EXISTS payment            CASCADE;
DROP TABLE IF EXISTS claim_decision     CASCADE;
DROP TABLE IF EXISTS investigation      CASCADE;
DROP TABLE IF EXISTS evidence           CASCADE;
DROP TABLE IF EXISTS claim              CASCADE;
DROP TABLE IF EXISTS insurance_policy   CASCADE;
DROP TABLE IF EXISTS vehicle            CASCADE;
DROP TABLE IF EXISTS insurance_company  CASCADE;
DROP TABLE IF EXISTS admin              CASCADE;
DROP TABLE IF EXISTS investigator       CASCADE;
DROP TABLE IF EXISTS customer           CASCADE;
DROP TABLE IF EXISTS user_account       CASCADE;

-- ---------------------------------------------------------------------
-- 1. Login identity (supertype of customer / investigator / admin)
-- ---------------------------------------------------------------------
CREATE TABLE user_account (
    account_id     SERIAL       PRIMARY KEY,
    username       VARCHAR(50)  NOT NULL UNIQUE,
    password_hash  VARCHAR(300) NOT NULL,
    role           VARCHAR(20)  NOT NULL
                   CHECK (role IN ('admin', 'customer', 'investigator'))
);

-- ---------------------------------------------------------------------
-- 2. Subtypes of user_account (one profile row per account)
-- ---------------------------------------------------------------------
CREATE TABLE customer (
    customer_id  SERIAL       PRIMARY KEY,
    account_id   INT          NOT NULL UNIQUE,
    name         VARCHAR(100) NOT NULL,
    email        VARCHAR(100) NOT NULL UNIQUE,
    phone        VARCHAR(20)  NOT NULL,
    address      VARCHAR(100) NOT NULL,
    FOREIGN KEY (account_id) REFERENCES user_account (account_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE investigator (
    investigator_id  SERIAL       PRIMARY KEY,
    account_id       INT          NOT NULL UNIQUE,
    name             VARCHAR(100) NOT NULL,
    email            VARCHAR(100) NOT NULL UNIQUE,
    phone            VARCHAR(20)  NOT NULL,
    specialization   VARCHAR(100),
    FOREIGN KEY (account_id) REFERENCES user_account (account_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE admin (
    admin_id    SERIAL       PRIMARY KEY,
    account_id  INT          NOT NULL UNIQUE,
    name        VARCHAR(100) NOT NULL,
    email       VARCHAR(100) NOT NULL UNIQUE,
    FOREIGN KEY (account_id) REFERENCES user_account (account_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- ---------------------------------------------------------------------
-- 3. Vehicles, insurers and policies
-- ---------------------------------------------------------------------
CREATE TABLE vehicle (
    vehicle_id           SERIAL      PRIMARY KEY,
    customer_id          INT         NOT NULL,
    registration_number  VARCHAR(20) NOT NULL UNIQUE,
    make                 VARCHAR(50) NOT NULL,
    model                VARCHAR(50) NOT NULL,
    year                 INT         NOT NULL CHECK (year BETWEEN 1950 AND 2100),
    FOREIGN KEY (customer_id) REFERENCES customer (customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE insurance_company (
    company_id    SERIAL       PRIMARY KEY,
    company_name  VARCHAR(100) NOT NULL UNIQUE,
    email         VARCHAR(100),
    phone         VARCHAR(20),
    address       VARCHAR(255)
);

CREATE TABLE insurance_policy (
    policy_id      SERIAL      PRIMARY KEY,
    vehicle_id     INT         NOT NULL,
    company_id     INT         NOT NULL,
    policy_number  VARCHAR(50) NOT NULL UNIQUE,
    policy_type    VARCHAR(30) NOT NULL,
    start_date     DATE        NOT NULL,
    end_date       DATE        NOT NULL,
    status         VARCHAR(20) NOT NULL DEFAULT 'Active'
                   CHECK (status IN ('Active', 'Expired', 'Cancelled')),
    CHECK (end_date > start_date),
    FOREIGN KEY (vehicle_id) REFERENCES vehicle (vehicle_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (company_id) REFERENCES insurance_company (company_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- ---------------------------------------------------------------------
-- 4. Claims and everything that hangs off a claim
-- ---------------------------------------------------------------------
CREATE TABLE claim (
    claim_id           SERIAL        PRIMARY KEY,
    policy_id          INT           NOT NULL,
    claim_date         DATE          NOT NULL DEFAULT CURRENT_DATE,
    accident_date      DATE          NOT NULL,
    accident_location  VARCHAR(255)  NOT NULL,
    description        TEXT,
    claim_amount       NUMERIC(12,2) NOT NULL CHECK (claim_amount > 0),
    status             VARCHAR(20)   NOT NULL DEFAULT 'Submitted'
                       CHECK (status IN ('Submitted', 'Under_Investigation',
                                         'Approved', 'Rejected')),
    CHECK (claim_date >= accident_date),
    FOREIGN KEY (policy_id) REFERENCES insurance_policy (policy_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Weak entity: cannot exist without its claim
CREATE TABLE evidence (
    evidence_id    SERIAL       PRIMARY KEY,
    claim_id       INT          NOT NULL,
    file_name      VARCHAR(255) NOT NULL,
    file_path      VARCHAR(500) NOT NULL,
    evidence_type  VARCHAR(30)  NOT NULL
                   CHECK (evidence_type IN ('Photo', 'Video', 'Police_Report', 'Document')),
    upload_date    DATE         NOT NULL DEFAULT CURRENT_DATE,
    FOREIGN KEY (claim_id) REFERENCES claim (claim_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- Associative entity: claim <-> investigator (many-to-many)
CREATE TABLE investigation (
    investigation_id    SERIAL      PRIMARY KEY,
    claim_id            INT         NOT NULL,
    investigator_id     INT         NOT NULL,
    investigation_date  DATE        NOT NULL DEFAULT CURRENT_DATE,
    findings            TEXT,
    status              VARCHAR(20) NOT NULL DEFAULT 'Assigned'
                        CHECK (status IN ('Assigned', 'In_Progress', 'Completed')),
    UNIQUE (claim_id, investigator_id),
    FOREIGN KEY (claim_id) REFERENCES claim (claim_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (investigator_id) REFERENCES investigator (investigator_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE claim_decision (
    decision_id       SERIAL        PRIMARY KEY,
    claim_id          INT           NOT NULL UNIQUE,
    decided_by        INT           NOT NULL,
    decision_date     DATE          NOT NULL DEFAULT CURRENT_DATE,
    decision_status   VARCHAR(20)   NOT NULL
                      CHECK (decision_status IN ('Approved', 'Rejected')),
    approved_amount   NUMERIC(12,2) CHECK (approved_amount >= 0),
    rejection_reason  TEXT,
    CHECK (
        (decision_status = 'Approved' AND approved_amount IS NOT NULL AND rejection_reason IS NULL)
        OR
        (decision_status = 'Rejected' AND rejection_reason IS NOT NULL AND approved_amount IS NULL)
    ),
    FOREIGN KEY (claim_id) REFERENCES claim (claim_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (decided_by) REFERENCES admin (admin_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE payment (
    payment_id         SERIAL        PRIMARY KEY,
    claim_id           INT           NOT NULL,
    payment_amount     NUMERIC(12,2) NOT NULL CHECK (payment_amount > 0),
    payment_date       DATE,
    payment_status     VARCHAR(20)   NOT NULL
                       CHECK (payment_status IN ('Pending', 'Paid', 'Partially_Paid')),
    payment_reference  VARCHAR(100),
    FOREIGN KEY (claim_id) REFERENCES claim (claim_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- ---------------------------------------------------------------------
-- 5. Indexes (PostgreSQL does not index foreign keys automatically)
-- ---------------------------------------------------------------------
CREATE INDEX idx_vehicle_customer        ON vehicle (customer_id);
CREATE INDEX idx_policy_vehicle          ON insurance_policy (vehicle_id);
CREATE INDEX idx_policy_company          ON insurance_policy (company_id);
CREATE INDEX idx_policy_end_date         ON insurance_policy (end_date);
CREATE INDEX idx_claim_policy            ON claim (policy_id);
CREATE INDEX idx_claim_status            ON claim (status);
CREATE INDEX idx_claim_date              ON claim (claim_date);
CREATE INDEX idx_evidence_claim          ON evidence (claim_id);
CREATE INDEX idx_investigation_investigator ON investigation (investigator_id);
CREATE INDEX idx_decision_admin          ON claim_decision (decided_by);
CREATE INDEX idx_payment_claim           ON payment (claim_id);
