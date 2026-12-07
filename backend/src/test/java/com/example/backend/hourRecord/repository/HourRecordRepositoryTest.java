package com.example.backend.hourRecord.repository;

import com.example.backend.activity.domain.ActivityType;
import com.example.backend.hourRecord.dto.request.CreateHourRecordRequest;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class HourRecordRepositoryTest {

    @Test
    void insert_shouldNotDuplicateAlreadySyncedOperation() {
        JdbcTemplate jdbcTemplate = mock(JdbcTemplate.class);
        HourRecordRepository repository = new HourRecordRepository(jdbcTemplate);
        UUID operationId = UUID.randomUUID();
        CreateHourRecordRequest request = new CreateHourRecordRequest(
                1,
                ActivityType.TEACHING,
                LocalDate.parse("2026-07-15"),
                new BigDecimal("1.5"),
                "",
                List.of(1001)
        );
        when(jdbcTemplate.queryForList(anyString(), eq(Integer.class), eq(operationId)))
                .thenReturn(List.of(1001));

        int insertedRows = repository.insert(
                request,
                List.of(1001),
                operationId,
                OffsetDateTime.parse("2026-07-15T10:00:00Z")
        );

        assertEquals(0, insertedRows);
        verify(jdbcTemplate, never()).update(anyString(), any(Object[].class));
    }

    @Test
    void insert_shouldRejectOperationIdReusedForDifferentVolunteers() {
        JdbcTemplate jdbcTemplate = mock(JdbcTemplate.class);
        HourRecordRepository repository = new HourRecordRepository(jdbcTemplate);
        UUID operationId = UUID.randomUUID();
        CreateHourRecordRequest request = new CreateHourRecordRequest(
                1,
                ActivityType.TEACHING,
                LocalDate.parse("2026-07-15"),
                new BigDecimal("1.5"),
                "",
                List.of(1002)
        );
        when(jdbcTemplate.queryForList(anyString(), eq(Integer.class), eq(operationId)))
                .thenReturn(List.of(1001));

        int insertedRows = repository.insert(
                request,
                List.of(1002),
                operationId,
                OffsetDateTime.parse("2026-07-15T10:00:00Z")
        );

        assertEquals(-1, insertedRows);
        verify(jdbcTemplate, never()).update(anyString(), any(Object[].class));
    }
}
