package com.example.backend.student.domain;

public record SeatPeriod(
        String id,
        String displayNameZhTw,
        String displayNameEn,
        int minRow,
        int maxRow,
        int minCol,
        int maxCol,
        String podiumDirection,
        int displayOrder
) {
    public boolean contains(Integer row, Integer col) {
        return row != null
                && col != null
                && row >= minRow
                && row <= maxRow
                && col >= minCol
                && col <= maxCol;
    }
}
