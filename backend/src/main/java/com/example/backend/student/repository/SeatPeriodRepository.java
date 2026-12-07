package com.example.backend.student.repository;

import java.util.List;

import com.example.backend.student.domain.SeatPeriod;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

@Repository
public class SeatPeriodRepository {
    private static final RowMapper<SeatPeriod> ROW_MAPPER = (resultSet, rowNumber) ->
            new SeatPeriod(
                    resultSet.getString("id"),
                    resultSet.getString("display_name_zh_tw"),
                    resultSet.getString("display_name_en"),
                    resultSet.getInt("min_row"),
                    resultSet.getInt("max_row"),
                    resultSet.getInt("min_col"),
                    resultSet.getInt("max_col"),
                    resultSet.getString("podium_direction"),
                    resultSet.getInt("display_order")
            );

    private final JdbcTemplate jdbcTemplate;

    public SeatPeriodRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public List<SeatPeriod> getAll() {
        String sql = """
            SELECT id, display_name_zh_tw, display_name_en,
                   min_row, max_row, min_col, max_col,
                   podium_direction, display_order
            FROM seat_period
            ORDER BY display_order, id
            """;

        return jdbcTemplate.query(sql, ROW_MAPPER);
    }

    public SeatPeriod findById(String id) {
        if (id == null) {
            return null;
        }

        String sql = """
            SELECT id, display_name_zh_tw, display_name_en,
                   min_row, max_row, min_col, max_col,
                   podium_direction, display_order
            FROM seat_period
            WHERE id = ?
            """;

        return jdbcTemplate.query(sql, ROW_MAPPER, id)
                .stream()
                .findFirst()
                .orElse(null);
    }
}
