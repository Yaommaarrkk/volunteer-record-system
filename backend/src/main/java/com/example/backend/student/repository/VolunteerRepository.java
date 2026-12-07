package com.example.backend.student.repository;

import java.util.List;
import java.time.OffsetDateTime;
import java.util.UUID;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;
import com.example.backend.student.domain.EducationLevel;
import com.example.backend.student.domain.Volunteer;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

@Repository
public class VolunteerRepository {
    private final JdbcTemplate jdbcTemplate;
    private static final RowMapper<Volunteer> VOLUNTEER_ROW_MAPPER =
            (resultSet, rowNumber) -> {
                return new Volunteer(
                        resultSet.getInt("id"),
                        resultSet.getString("name"),
                        resultSet.getInt("age"),
                        resultSet.getObject("birthday_month", Integer.class),
                        resultSet.getObject("birthday_day", Integer.class),
                        resultSet.getTimestamp("updated_at").toInstant()
                );
            };
    private static final RowMapper<Volunteer.SeatAssignment> SEAT_ASSIGNMENT_ROW_MAPPER =
            (resultSet, rowNum) -> {
                // 使用getObject 因為getInt會把null變成0
                Integer seatRow =
                        resultSet.getObject("seat_row", Integer.class);

                Integer seatCol =
                        resultSet.getObject("seat_col", Integer.class);

                return new Volunteer.SeatAssignment(
                        resultSet.getString("period"),
                        new Volunteer.Seat(seatRow, seatCol)
                );
            };

    public VolunteerRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

//    private final List<Volunteer> test_volunteers = List.of(
//            new Volunteer(1001, "卓辰妍", 8, new Volunteer.Seat(1, 1)),
//            new Volunteer(1002, "潘勇仁", 10, new Volunteer.Seat(1, 2)),
//            new Volunteer(2001, "潘艾琳", 13, null)
//    );
//
//    List<Volunteer> volunteer_ptr = test_volunteers;

    public List<Volunteer> getAll() {
        String sql = """
            SELECT id, name, age, birthday_month, birthday_day, updated_at
            FROM volunteer
            ORDER BY age, name
            """;

        List<Volunteer> volunteers = jdbcTemplate.query(sql, VOLUNTEER_ROW_MAPPER);
        volunteers.forEach(this::loadSeats);
        return volunteers;
    }

    public Volunteer findByName(String name) {
        // 傳變數進去 用'?'代替 變數則接在query的第三個參數
        String sql = """
            SELECT id, name, age, birthday_month, birthday_day, updated_at
            FROM volunteer
            WHERE name = ?
            """;

        List<Volunteer> volunteers =
                jdbcTemplate.query(sql, VOLUNTEER_ROW_MAPPER, name);

        Volunteer volunteer = volunteers.stream()
                .findFirst()
                .orElse(null);

        if (volunteer != null) {
            loadSeats(volunteer);
        }
        return volunteer;
    }

    public Integer nextId(EducationLevel educationLevel) {
        // elementary_volunteer_id_seq 和 junior_high_volunteer_id_seq 是 sequence
        // 製作流水號 小學的1000開始 國中的2000開始
        String sql = switch (educationLevel) {
            case ELEMENTARY_SCHOOL ->
                    "SELECT nextval('elementary_volunteer_id_seq')";
            case JUNIOR_HIGH_SCHOOL ->
                    "SELECT nextval('junior_high_volunteer_id_seq')";
            default -> throw new IllegalArgumentException("目前只支援國小與國中");
        };

        // queryForObject 只能有 1 row
        // 而 sequence 只有一個值
        Long id = jdbcTemplate.queryForObject(sql, Long.class);
        if (id == null) {
            throw new IllegalStateException("無法取得學生流水號");
        }

        return Math.toIntExact(id);
    }

    @Transactional
    public int insert(Volunteer volunteer) {
        // 傳變數進去 用'?'代替 變數則接在query的第三個參數
        String sql = """
            INSERT INTO volunteer (id, name, age, birthday_month, birthday_day)
            VALUES (?, ?, ?, ?, ?)
            """;

        int insertedRows = jdbcTemplate.update(
                sql,
                volunteer.getId(),
                volunteer.getName(),
                volunteer.getAge(),
                volunteer.getBirthdayMonth(),
                volunteer.getBirthdayDay()
        );

        String seatSql = """
            INSERT INTO volunteer_seat (volunteer_id, period, seat_row, seat_col)
            VALUES (?, ?, ?, ?)
            """;

        for (Volunteer.SeatAssignment assignment : volunteer.getSeats()) {
            jdbcTemplate.update(
                    seatSql,
                    volunteer.getId(),
                    assignment.getPeriod(),
                    assignment.getSeat().getRow(),
                    assignment.getSeat().getCol()
            );
        }

        return insertedRows;
    }

    private void loadSeats(Volunteer volunteer) {
        // 依照學生ID 從座位表數據表 取出對應的學期/座位x/座位y
        String sql = """
            SELECT period, seat_row, seat_col
            FROM volunteer_seat
            WHERE volunteer_id = ?
            ORDER BY period
            """;

        List<Volunteer.SeatAssignment> seats =
            jdbcTemplate.query(sql, SEAT_ASSIGNMENT_ROW_MAPPER, volunteer.getId());

        seats.forEach(volunteer::addSeat);
    }

    public int deleteById(Integer id) {
        String sql = """
            DELETE FROM volunteer
            WHERE id = ?
            """;

        return jdbcTemplate.update(sql, id);
    }

    public int updateAllAge(int delta) {
        String sql = """
            UPDATE volunteer
            SET age = age + ?
            """;

        return jdbcTemplate.update(sql, delta);
    }

    public int updateName(Integer id, String name) {
        String sql = """
            UPDATE volunteer
            SET name = ?
            WHERE id = ?
            """;

        return jdbcTemplate.update(sql, name, id);
    }

    public int updateAge(Integer id, Integer age) {
        String sql = """
            UPDATE volunteer
            SET age = ?
            WHERE id = ?
            """;

        return jdbcTemplate.update(sql, age, id);
    }

    public int updateBirthday(Integer id, Integer month, Integer day) {
        String sql = """
            UPDATE volunteer
            SET birthday_month = ?, birthday_day = ?
            WHERE id = ?
            """;

        return jdbcTemplate.update(sql, month, day, id);
    }

    public boolean existsById(Integer id) {
        String sql = """
            SELECT EXISTS (
                SELECT 1
                FROM volunteer
                WHERE id = ?
            )
            """;

        Boolean exists = jdbcTemplate.queryForObject(sql, Boolean.class, id);
        return Boolean.TRUE.equals(exists);
    }

    @Transactional
    public boolean updateSeat(
            Integer id,
            String period,
            Integer row,
            Integer col,
            OffsetDateTime clientModifiedAt,
            UUID operationId
    ) {
        String syncStateSql = """
            INSERT INTO volunteer_seat_sync_state (
                volunteer_id,
                period,
                seat_row,
                seat_col,
                client_modified_at,
                operation_id
            )
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT (volunteer_id, period)
            DO UPDATE SET
                seat_row = EXCLUDED.seat_row,
                seat_col = EXCLUDED.seat_col,
                client_modified_at = EXCLUDED.client_modified_at,
                operation_id = EXCLUDED.operation_id
            WHERE (
                volunteer_seat_sync_state.client_modified_at,
                volunteer_seat_sync_state.operation_id
            ) < (EXCLUDED.client_modified_at, EXCLUDED.operation_id)
            """;

        int stateUpdated = jdbcTemplate.update(
                syncStateSql,
                id,
                period,
                row,
                col,
                clientModifiedAt,
                operationId
        );
        if (stateUpdated == 0) {
            return false;
        }

        if (row == null && col == null) {
            jdbcTemplate.update(
                    "DELETE FROM volunteer_seat WHERE volunteer_id = ? AND period = ?",
                    id,
                    period
            );
            return true;
        }

        String insertSql = """
            INSERT INTO volunteer_seat (volunteer_id, period, seat_row, seat_col)
            VALUES (?, ?, ?, ?)
            ON CONFLICT (volunteer_id, period)
            DO UPDATE SET
                seat_row = EXCLUDED.seat_row,
                seat_col = EXCLUDED.seat_col
            """;
        jdbcTemplate.update(insertSql, id, period, row, col);
        return true;
    }

}
