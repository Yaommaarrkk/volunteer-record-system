BEGIN;

CREATE TABLE seat_period (
    id VARCHAR(40) PRIMARY KEY CHECK (id ~ '^[A-Z0-9_]+$'),
    display_name_zh_tw VARCHAR(100) NOT NULL,
    display_name_en VARCHAR(100) NOT NULL,
    min_row INTEGER NOT NULL,
    max_row INTEGER NOT NULL,
    min_col INTEGER NOT NULL,
    max_col INTEGER NOT NULL,
    podium_direction VARCHAR(10) NOT NULL
        CHECK (podium_direction IN ('TOP', 'BOTTOM', 'LEFT', 'RIGHT')),
    display_order INTEGER NOT NULL UNIQUE,
    CHECK (min_row <= max_row),
    CHECK (min_col <= max_col)
);

INSERT INTO seat_period (
    id,
    display_name_zh_tw,
    display_name_en,
    min_row,
    max_row,
    min_col,
    max_col,
    podium_direction,
    display_order
) VALUES
    (
        'YEAR_114_SECOND_SEMESTER',
        '114下',
        'Year 114 - Second Semester',
        1, 5, 1, 4,
        'TOP',
        1
    ),
    (
        'YEAR_115_SUMMER',
        '115暑假',
        'Year 115 - Summer',
        1, 5, 1, 4,
        'TOP',
        2
    ),
    (
        'YEAR_115_FIRST_SEMESTER',
        '115上(一)',
        'Year 115 - First Semester (1)',
        0, 6, 1, 3,
        'LEFT',
        3
    ),
    (
        'YEAR_115_FIRST_SEMESTER_2',
        '115上(二)',
        'Year 115 - First Semester (2)',
        0, 6, 1, 3,
        'LEFT',
        4
    );

ALTER TABLE volunteer_seat
    DROP CONSTRAINT IF EXISTS volunteer_seat_seat_row_check,
    DROP CONSTRAINT IF EXISTS volunteer_seat_seat_col_check,
    ADD CONSTRAINT volunteer_seat_period_fkey
        FOREIGN KEY (period) REFERENCES seat_period (id) ON DELETE RESTRICT;

COMMIT;
