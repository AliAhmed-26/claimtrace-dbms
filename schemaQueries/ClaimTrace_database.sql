DROP TABLE IF EXISTS payment;
DROP TABLE IF EXISTS claim_decision;
DROP TABLE IF EXISTS investigation;
DROP TABLE IF EXISTS evidence;
DROP TABLE IF EXISTS claim;
DROP TABLE IF EXISTS insurance_policy;
DROP TABLE IF EXISTS vehicle;
DROP TABLE IF EXISTS insurance_company;
DROP TABLE IF EXISTS admin;
DROP TABLE IF EXISTS investigator;
DROP TABLE IF EXISTS customer;
DROP TABLE IF EXISTS user_account;


CREATE TABLE user_account (
	account_id SERIAL PRIMARY KEY,
	username VARCHAR(50) NOT NULL UNIQUE,
	password_hash VARCHAR(300) NOT NULL,
	role VARCHAR(20) NOT NULL 
	CHECK(
		role IN ('admin', 'customer', 'investigator')	
	)
);

CREATE TABLE customer(
	customer_id SERIAL PRIMARY KEY,
	account_id INT NOT NULL UNIQUE,
	name VARCHAR (20) NOT NULL,
	email VARCHAR(40) NOT NULL UNIQUE,
	phone VARCHAR(12) NOT NULL ,
	address VARCHAR(100) NOT NULL,
	FOREIGN KEY (account_id) REFERENCES user_account(account_id) ON DELETE CASCADE
);

CREATE TABLE investigator (
	investigator_id SERIAL PRIMARY KEY,
	account_id INT NOT NULL UNIQUE,
	name VARCHAR(20) NOT NULL,
	email VARCHAR (30) UNIQUE NOT NULL,
	phone VARCHAR (12) NOT NULL,
	specialization VARCHAR(100),
	FOREIGN KEY (account_id) REFERENCES user_account(account_id) ON DELETE CASCADE
);

CREATE TABLE admin (
    admin_id SERIAL PRIMARY KEY,
	account_id INT NOT NULL UNIQUE REFERENCES user_account
	(account_id) ON DELETE CASCADE,
	name  VARCHAR(100) NOT NULL,
	email VARCHAR (100) NOT NULL UNIQUE
);

CREATE TABLE vehicle (
    vehicle_id SERIAL PRIMARY KEY,
	customer_id INT NOT NULL REFERENCES customer (customer_id),
	registration_number  VARCHAR(20) NOT NULL UNIQUE,
	make VARCHAR(50) NOT NULL,
    model VARCHAR(50) NOT NULL,
    year INT NOT NULL CHECK (year BETWEEN 1950 AND 2100)
);

CREATE TABLE insurance_company (
    company_id SERIAL PRIMARY KEY,
    company_name VARCHAR(100) NOT NULL UNIQUE,
    email VARCHAR(100),
    phone VARCHAR(20),
    address VARCHAR(255)
);

CREATE TABLE insurance_policy (
    policy_id SERIAL PRIMARY KEY,
    vehicle_id INT NOT NULL REFERENCES vehicle(vehicle_id),
    company_id INT NOT NULL REFERENCES insurance_company(company_id),
    policy_number VARCHAR(50) NOT NULL UNIQUE,
    policy_type VARCHAR(30) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK (status IN ('Active','Expired','Cancelled')),
    CHECK (end_date > start_date)
);

CREATE TABLE claim (
    claim_id SERIAL PRIMARY KEY,
    policy_id INT NOT NULL REFERENCES insurance_policy(policy_id),
    claim_date DATE NOT NULL DEFAULT CURRENT_DATE,
    accident_date DATE NOT NULL,
    accident_location VARCHAR(255) NOT NULL,
    description TEXT,
    claim_amount NUMERIC(12,2) NOT NULL CHECK (claim_amount > 0),
    status VARCHAR(20) NOT NULL DEFAULT 'Submitted'
    CHECK (status IN ('Submitted','Under_Investigation','Approved','Rejected')),
    CHECK (claim_date >= accident_date)
);

CREATE TABLE evidence (
    evidence_id SERIAL PRIMARY KEY,
    claim_id INT NOT NULL REFERENCES claim(claim_id) ON DELETE CASCADE,
    file_name VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    evidence_type VARCHAR(30) NOT NULL
	CHECK (evidence_type IN ('Photo','Video','Police_Report','Document')),
    upload_date DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE investigation (
    investigation_id SERIAL PRIMARY KEY,
    claim_id INT NOT NULL REFERENCES claim(claim_id),
    investigator_id INT NOT NULL REFERENCES investigator(investigator_id),
    investigation_date DATE NOT NULL DEFAULT CURRENT_DATE,
    findings TEXT,
    status VARCHAR(20) NOT NULL DEFAULT 'Assigned'
    CHECK (status IN ('Assigned','In_Progress','Completed')),
    UNIQUE (claim_id, investigator_id)
);

CREATE TABLE claim_decision (
    decision_id SERIAL PRIMARY KEY,
    claim_id INT NOT NULL UNIQUE REFERENCES claim(claim_id),
    decided_by INT NOT NULL REFERENCES admin(admin_id),
    decision_date DATE NOT NULL DEFAULT CURRENT_DATE,
    decision_status VARCHAR(20) NOT NULL
    CHECK (decision_status IN ('Approved','Rejected')),
    approved_amount NUMERIC(12,2) CHECK (approved_amount >= 0),
    rejection_reason TEXT,
    CHECK (
        (decision_status = 'Approved' AND approved_amount IS NOT NULL AND rejection_reason IS NULL)
        OR
        (decision_status = 'Rejected' AND rejection_reason IS NOT NULL AND approved_amount IS NULL)
    )
);

CREATE TABLE payment (
    payment_id SERIAL PRIMARY KEY,
    claim_id INT NOT NULL REFERENCES claim(claim_id),
    payment_amount NUMERIC(12,2) NOT NULL CHECK (payment_amount > 0),
    payment_date DATE,
    payment_status VARCHAR(20) NOT NULL CHECK (payment_status IN ('Pending','Paid','Partially_Paid')),
    payment_reference VARCHAR(100)
);

