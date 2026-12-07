ALTER TABLE volunteer_seat
    DROP CONSTRAINT IF EXISTS volunteer_seat_seat_row_check;

ALTER TABLE volunteer_seat
    ADD CONSTRAINT volunteer_seat_seat_row_check
    CHECK (seat_row BETWEEN 0 AND 6);
