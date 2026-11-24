-- Lettings agency source database for PropertyLens

CREATE TABLE IF NOT EXISTS properties (
    property_id    SERIAL PRIMARY KEY,
    address_line1  TEXT NOT NULL,
    address_line2  TEXT,
    address_line3  TEXT,
    town           TEXT NOT NULL,
    postcode       TEXT NOT NULL,
    property_type  TEXT NOT NULL,          -- flat, terraced, semi, detached
    bedrooms       INT  NOT NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS guests (
    guest_id    SERIAL PRIMARY KEY,
    first_name  TEXT NOT NULL,
    last_name   TEXT NOT NULL,
    email       TEXT NOT NULL UNIQUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS bookings (
    booking_id    SERIAL PRIMARY KEY,
    property_id   INT NOT NULL REFERENCES properties(property_id),
    guest_id      INT NOT NULL REFERENCES guests(guest_id),
    check_in      DATE NOT NULL,
    check_out     DATE NOT NULL,
    nightly_rate  NUMERIC(10,2) NOT NULL,
    status        TEXT NOT NULL CHECK (status IN ('confirmed', 'completed', 'cancelled')),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (check_out > check_in)
);

-- Keep updated_at correct automatically whenever a row changes
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER properties_updated BEFORE UPDATE ON properties
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE OR REPLACE TRIGGER guests_updated BEFORE UPDATE ON guests
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE OR REPLACE TRIGGER bookings_updated BEFORE UPDATE ON bookings
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();