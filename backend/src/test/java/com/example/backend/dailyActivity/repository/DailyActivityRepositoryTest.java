package com.example.backend.dailyActivity.repository;

import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class DailyActivityRepositoryTest {

    @Test
    void save_shouldNotOverwriteNewerActivity() {
        JdbcTemplate jdbcTemplate = mock(JdbcTemplate.class);
        DailyActivityRepository repository = new DailyActivityRepository(jdbcTemplate);
        when(jdbcTemplate.update(anyString(), any(Object[].class))).thenReturn(0);

        int saved = repository.save(
                LocalDate.parse("2026-07-15"),
                "閱讀",
                OffsetDateTime.parse("2026-07-15T10:00:00Z"),
                UUID.randomUUID()
        );

        assertEquals(0, saved);
        verify(jdbcTemplate).update(anyString(), any(Object[].class));
        verify(jdbcTemplate, never()).update(
                org.mockito.ArgumentMatchers.contains("INSERT INTO daily_activity (activity_date, description)"),
                any(Object[].class)
        );
    }
}
