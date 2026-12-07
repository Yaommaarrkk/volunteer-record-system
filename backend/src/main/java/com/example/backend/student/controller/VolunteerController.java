package com.example.backend.student.controller;

import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.bind.annotation.CrossOrigin;

import com.example.backend.student.domain.Volunteer;
import com.example.backend.student.domain.SeatPeriod;
import com.example.backend.student.dto.request.CreateVolunteerRequest;
import com.example.backend.student.dto.request.UpdateAllVolunteerAgeRequest;
import com.example.backend.student.dto.request.UpdateVolunteerAgeRequest;
import com.example.backend.student.dto.request.UpdateVolunteerBirthdayRequest;
import com.example.backend.student.dto.request.UpdateVolunteerNameRequest;
import com.example.backend.student.dto.request.UpdateVolunteerSeatRequest;
import com.example.backend.student.repository.VolunteerRepository;
import com.example.backend.student.repository.SeatPeriodRepository;
import com.example.backend.common.dto.response.Response;
import com.example.backend.common.util.ApiResponse;

import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.UUID;

@RestController
@RequestMapping("/api")
@CrossOrigin(origins = {
        "http://127.0.0.1:3000",
        "http://localhost:3000",
        "https://volunteer-record-system-frontend.onrender.com"
})
public class VolunteerController {

    private final VolunteerRepository volunteerRepository;
    private final SeatPeriodRepository seatPeriodRepository;

    public VolunteerController(
            VolunteerRepository volunteerRepository,
            SeatPeriodRepository seatPeriodRepository
    ) {
        this.volunteerRepository = volunteerRepository;
        this.seatPeriodRepository = seatPeriodRepository;
    }

    @GetMapping("/volunteer/{name}")
    public ResponseEntity<Response<Volunteer>> getVolunteer(@PathVariable String name) {
        Volunteer volunteer = volunteerRepository.findByName(name);
        if(volunteer != null) {
            return ResponseEntity.ok(ApiResponse.success(volunteer));
        }

        return ResponseEntity
                .status(HttpStatus.NOT_FOUND)
                .body(ApiResponse.fail("名稱: <" + name + "> 不存在"));

    }

    @GetMapping("/volunteers")
    public ResponseEntity<Response<List<Volunteer>>> getVolunteers() {
        List<Volunteer> volunteers = volunteerRepository.getAll();
        return ResponseEntity.ok(
                ApiResponse.success(volunteers)
        );
    }

    @GetMapping("/seat-periods")
    public ResponseEntity<Response<List<SeatPeriod>>> getSeatPeriods() {
        return ResponseEntity.ok(ApiResponse.success(seatPeriodRepository.getAll()));
    }
    
    @PostMapping("/volunteer")
    public ResponseEntity<Response<Void>> createVolunteer(@RequestBody CreateVolunteerRequest request) {
        try {
            Integer birthdayMonth = request.birthdayMonth();
            Integer birthdayDay = request.birthdayDay();
            boolean bothBirthdayFieldsEmpty = birthdayMonth == null && birthdayDay == null;
            boolean bothBirthdayFieldsValid = birthdayMonth != null && birthdayDay != null
                    && birthdayMonth >= 1 && birthdayMonth <= 12
                    && birthdayDay >= 1 && birthdayDay <= 31;
            if (!bothBirthdayFieldsEmpty && !bothBirthdayFieldsValid) {
                return ResponseEntity
                        .status(HttpStatus.BAD_REQUEST)
                        .body(ApiResponse.fail("生日月份與日期需同時填寫，月份為 1–12、日期為 1–31"));
            }

            Integer id = volunteerRepository.nextId(request.educationLevel());
            Volunteer volunteer = new Volunteer(
                    id,
                    request.name(),
                    request.age(),
                    request.birthdayMonth(),
                    request.birthdayDay(),
                    null
            );

            if (request.seats() != null) {
                for (CreateVolunteerRequest.SeatAssignmentRequest assignment : request.seats()) {
                    if (assignment != null && assignment.seat() != null) {
                        SeatPeriod period = seatPeriodRepository.findById(assignment.period());
                        if (period == null) {
                            return ResponseEntity
                                    .status(HttpStatus.BAD_REQUEST)
                                    .body(ApiResponse.fail("學期設定不存在"));
                        }

                        if (!period.contains(assignment.seat().row(), assignment.seat().col())) {
                            return ResponseEntity
                                    .status(HttpStatus.BAD_REQUEST)
                                    .body(ApiResponse.fail("座位資料超出可選範圍"));
                        }

                        volunteer.addSeat(
                                new Volunteer.SeatAssignment(
                                        assignment.period(),
                                        new Volunteer.Seat(
                                                assignment.seat().row(),
                                                assignment.seat().col()
                                        )
                                )
                        );
                    }
                }
            }

            int insertedRows = volunteerRepository.insert(volunteer);
            if (insertedRows != 1) { // 新增一位學生所以應回傳1
                return ResponseEntity
                        .status(HttpStatus.INTERNAL_SERVER_ERROR)
                        .body(ApiResponse.fail("新增學生失敗"));
            }

            return ResponseEntity
                    .status(HttpStatus.CREATED)
                    .body(ApiResponse.success("新增學生成功", null));
        } catch (IllegalArgumentException error) {
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.fail(error.getMessage()));
        }
    }

    @DeleteMapping("/volunteer/{id}")
    public ResponseEntity<Response<Void>> deleteVolunteer(@PathVariable Integer id) {
        int deletedRows;
        try {
            deletedRows = volunteerRepository.deleteById(id);
        } catch (DataIntegrityViolationException error) {
            return ResponseEntity
                    .status(HttpStatus.CONFLICT)
                    .body(ApiResponse.fail("這位學生已有時數紀錄，不能直接刪除"));
        }

        if (deletedRows == 0) {
            return ResponseEntity
                    .status(HttpStatus.NOT_FOUND)
                    .body(ApiResponse.fail("編號: <" + id + "> 不存在"));
        }

        return ResponseEntity.ok(
                ApiResponse.success("刪除學生成功", null)
        );
    }

    @PatchMapping("/volunteer/age")
    public ResponseEntity<Response<Void>> updateAllVolunteerAge( // 修改學年 實際作為：所有學生年齡增減
            @RequestBody UpdateAllVolunteerAgeRequest request
    ) {
        if (request.delta() == null || request.delta() != 1 && request.delta() != -1) {
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.fail("年齡調整值只能為 1 或 -1"));
        }

        int updatedRows = volunteerRepository.updateAllAge(request.delta());
        if (updatedRows == 0) {
            return ResponseEntity.ok(ApiResponse.success("目前沒有學生資料可供更新", null));
        }

        return ResponseEntity.ok(ApiResponse.success("修改學年(所有學生age)成功", null));
    }


    @PatchMapping("/volunteer/{id}/name")
    public ResponseEntity<Response<Void>> updateVolunteerName(
            @PathVariable Integer id,
            @RequestBody UpdateVolunteerNameRequest request
    ) {
        if (request.name() == null || request.name().trim().isEmpty()) {
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.fail("姓名不能為空"));
        }

        int updatedRows = volunteerRepository.updateName(id, request.name().trim());
        if (updatedRows == 0) {
            return volunteerNotFound(id);
        }

        return ResponseEntity.ok(ApiResponse.success("修改姓名成功", null));
    }

    @PatchMapping("/volunteer/{id}/age")
    public ResponseEntity<Response<Void>> updateVolunteerAge(
            @PathVariable Integer id,
            @RequestBody UpdateVolunteerAgeRequest request
    ) {
        if (request.age() == null || request.age() < 5 || request.age() > 15) {
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.fail("年級資料超出可選範圍"));
        }

        int updatedRows = volunteerRepository.updateAge(id, request.age());
        if (updatedRows == 0) {
            return volunteerNotFound(id);
        }

        return ResponseEntity.ok(ApiResponse.success("修改年級成功", null));
    }

    @PatchMapping("/volunteer/{id}/birthday")
    public ResponseEntity<Response<Void>> updateVolunteerBirthday(
            @PathVariable Integer id,
            @RequestBody UpdateVolunteerBirthdayRequest request
    ) {
        Integer month = request.birthdayMonth();
        Integer day = request.birthdayDay();
        boolean bothEmpty = month == null && day == null;
        boolean bothPresentAndValid = month != null && day != null
                && month >= 1 && month <= 12 && day >= 1 && day <= 31;

        if (!bothEmpty && !bothPresentAndValid) {
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.fail("生日月份與日期需同時填寫，月份為 1–12、日期為 1–31"));
        }

        int updatedRows = volunteerRepository.updateBirthday(id, month, day);
        if (updatedRows == 0) {
            return volunteerNotFound(id);
        }

        return ResponseEntity.ok(ApiResponse.success("更新生日成功", null));
    }

    @PatchMapping("/volunteer/{id}/seat/{period}")
    public ResponseEntity<Response<Void>> updateVolunteerSeat(
            @PathVariable Integer id,
            @PathVariable String period,
            @RequestBody UpdateVolunteerSeatRequest request,
            @RequestHeader(value = "X-Offline-Operation-Id", required = false) UUID operationId,
            @RequestHeader(value = "X-Client-Modified-At", required = false) OffsetDateTime clientModifiedAt
    ) {
        if (!volunteerRepository.existsById(id)) {
            return volunteerNotFound(id);
        }

        SeatPeriod seatPeriod = seatPeriodRepository.findById(period);
        if (seatPeriod == null) {
            return ResponseEntity
                    .status(HttpStatus.NOT_FOUND)
                    .body(ApiResponse.fail("學期設定不存在"));
        }

        boolean isClearingSeat = request.row() == null && request.col() == null;
        boolean isValidSeat =
                seatPeriod.contains(
                        request.row(),
                        request.col()
                );

        if (!isClearingSeat && !isValidSeat) {
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.fail("座位資料超出可選範圍"));
        }

        boolean updated = volunteerRepository.updateSeat(
                id,
                period,
                request.row(),
                request.col(),
                clientModifiedAt == null ? OffsetDateTime.now(ZoneOffset.UTC) : clientModifiedAt,
                operationId == null ? UUID.randomUUID() : operationId
        );
        if (!updated) {
            return ResponseEntity.ok(ApiResponse.success("已有較新的座位操作，保留較新結果", null));
        }
        return ResponseEntity.ok(ApiResponse.success("修改座位成功", null));
    }

    private ResponseEntity<Response<Void>> volunteerNotFound(Integer id) {
        return ResponseEntity
                .status(HttpStatus.NOT_FOUND)
                .body(ApiResponse.fail("編號: <" + id + "> 不存在"));
    }

}
