package com.example.backend.dailyActivity.repository;

import com.example.backend.dailyActivity.domain.DailyActivity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;

@Repository
public class DailyActivityRepository {
    private final JdbcTemplate jdbcTemplate;

    private static final RowMapper<DailyActivity> DAILY_ACTIVITY_ROW_MAPPER =
            (resultSet, rowNumber) -> new DailyActivity(
                    resultSet.getObject("activity_date", LocalDate.class),
                    resultSet.getString("description"),
                    resultSet.getTimestamp("updated_at").toInstant()
            );

    public DailyActivityRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public List<DailyActivity> getPage(int offset, int limit) {
        String sql = """
            SELECT
                activity_date,
                description,
                updated_at
            FROM daily_activity
            ORDER BY activity_date DESC
            LIMIT ?
            OFFSET ?
            """;

        return jdbcTemplate.query(sql, DAILY_ACTIVITY_ROW_MAPPER, limit, offset);
    }

    public long getCount() {
        Long count = jdbcTemplate.queryForObject(
                "SELECT COUNT(*) FROM daily_activity",
                Long.class
        );
        return count == null ? 0L : count;
    }

    @Transactional
    public int save(
            LocalDate activityDate,
            String description,
            OffsetDateTime clientModifiedAt,
            UUID operationId
    ) {
        String syncStateSql = """
            INSERT INTO daily_activity_sync_state (
                activity_date,
                description,
                is_deleted,
                client_modified_at,
                operation_id
            )
            VALUES (?, ?, FALSE, ?, ?)
            ON CONFLICT (activity_date)
            DO UPDATE SET
                description = EXCLUDED.description,
                is_deleted = FALSE,
                client_modified_at = EXCLUDED.client_modified_at,
                operation_id = EXCLUDED.operation_id
            WHERE (
                daily_activity_sync_state.client_modified_at,
                daily_activity_sync_state.operation_id
            ) < (EXCLUDED.client_modified_at, EXCLUDED.operation_id)
            """;

        int stateUpdated = jdbcTemplate.update(
                syncStateSql,
                activityDate,
                description,
                clientModifiedAt,
                operationId
        );
        if (stateUpdated == 0) {
            return 0;
        }

        String activitySql = """
            INSERT INTO daily_activity (activity_date, description)
            VALUES (?, ?)
            ON CONFLICT (activity_date)
            DO UPDATE SET description = EXCLUDED.description
            """;
        jdbcTemplate.update(activitySql, activityDate, description);
        return 1;
    }

    @Transactional
    public int deleteByDates(List<LocalDate> activityDates) {
        String existsSql = """
            SELECT EXISTS (
                SELECT 1
                FROM daily_activity
                WHERE activity_date = ?
            )
            """;

        boolean allActivitiesExist = activityDates.stream()
                .allMatch(activityDate -> Boolean.TRUE.equals(
                        jdbcTemplate.queryForObject(existsSql, Boolean.class, activityDate)
                ));
        if (!allActivitiesExist) {
            return -1;
        }

        int deletedRows = 0;
        for (LocalDate activityDate : activityDates) {
            int stateUpdated = jdbcTemplate.update(
                    """
                    INSERT INTO daily_activity_sync_state (
                        activity_date,
                        description,
                        is_deleted,
                        client_modified_at,
                        operation_id
                    )
                    VALUES (?, NULL, TRUE, ?, ?)
                    ON CONFLICT (activity_date)
                    DO UPDATE SET
                        description = NULL,
                        is_deleted = TRUE,
                        client_modified_at = EXCLUDED.client_modified_at,
                        operation_id = EXCLUDED.operation_id
                    WHERE (
                        daily_activity_sync_state.client_modified_at,
                        daily_activity_sync_state.operation_id
                    ) < (EXCLUDED.client_modified_at, EXCLUDED.operation_id)
                    """,
                    activityDate,
                    OffsetDateTime.now(ZoneOffset.UTC),
                    UUID.randomUUID()
            );
            if (stateUpdated > 0) {
                deletedRows += jdbcTemplate.update(
                        "DELETE FROM daily_activity WHERE activity_date = ?",
                        activityDate
                );
            }
        }
        return deletedRows;
    }
}
