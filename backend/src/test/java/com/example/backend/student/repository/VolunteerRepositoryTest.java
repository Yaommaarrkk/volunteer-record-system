package com.example.backend.student.repository;

import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

import java.time.OffsetDateTime;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class VolunteerRepositoryTest {

    @Test
    void updateSeat_shouldKeepNewerSeatWhenOperationIsStale() {
        JdbcTemplate jdbcTemplate = mock(JdbcTemplate.class);
        VolunteerRepository repository = new VolunteerRepository(jdbcTemplate);
        when(jdbcTemplate.update(anyString(), any(Object[].class))).thenReturn(0);

        boolean updated = repository.updateSeat(
                1001,
                "YEAR_115_FIRST_SEMESTER_2",
                2,
                1,
                OffsetDateTime.parse("2026-07-15T10:00:00Z"),
                UUID.randomUUID()
        );

        assertFalse(updated);
        verify(jdbcTemplate).update(anyString(), any(Object[].class));
        verify(jdbcTemplate, never()).update(
                org.mockito.ArgumentMatchers.contains("DELETE FROM volunteer_seat"),
                any(Object[].class)
        );
    }
}
