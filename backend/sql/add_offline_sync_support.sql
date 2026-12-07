BEGIN;

-- Run after create_seat_period.sql so seat_period is available.
ALTER TABLE hour_record
    ADD COLUMN client_mutation_id UUID,
    ADD COLUMN client_mutation_item INTEGER,
    ADD COLUMN client_created_at TIMESTAMPTZ,
    ADD CONSTRAINT hour_record_client_mutation_fields_check
        CHECK ((client_mutation_id IS NULL) = (client_mutation_item IS NULL));

CREATE UNIQUE INDEX hour_record_client_mutation_item_unique
    ON hour_record (client_mutation_id, client_mutation_item);

CREATE TABLE volunteer_seat_sync_state (
    volunteer_id INTEGER NOT NULL REFERENCES volunteer(id) ON DELETE CASCADE,
    period VARCHAR(40) NOT NULL REFERENCES seat_period(id) ON DELETE RESTRICT,
    seat_row INTEGER,
    seat_col INTEGER,
    client_modified_at TIMESTAMPTZ NOT NULL,
    operation_id UUID NOT NULL,
    PRIMARY KEY (volunteer_id, period),
    CHECK ((seat_row IS NULL) = (seat_col IS NULL))
);

INSERT INTO volunteer_seat_sync_state (
    volunteer_id,
    period,
    seat_row,
    seat_col,
    client_modified_at,
    operation_id
)
SELECT
    volunteer_id,
    period,
    seat_row,
    seat_col,
    CURRENT_TIMESTAMP,
    '00000000-0000-0000-0000-000000000000'
FROM volunteer_seat;

CREATE TABLE daily_activity_sync_state (
    activity_date DATE PRIMARY KEY,
    description VARCHAR(120),
    is_deleted BOOLEAN NOT NULL,
    client_modified_at TIMESTAMPTZ NOT NULL,
    operation_id UUID NOT NULL,
    CHECK (
        (is_deleted AND description IS NULL)
        OR (NOT is_deleted AND description IS NOT NULL)
    )
);

INSERT INTO daily_activity_sync_state (
    activity_date,
    description,
    is_deleted,
    client_modified_at,
    operation_id
)
SELECT
    activity_date,
    description,
    FALSE,
    CURRENT_TIMESTAMP,
    '00000000-0000-0000-0000-000000000000'
FROM daily_activity;

COMMIT;
