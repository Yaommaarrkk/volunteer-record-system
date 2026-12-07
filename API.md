# API

目前 Controller 實作是 API 的最終依據。本機 base URL 為 `http://127.0.0.1:8080`，正式環境為 `https://volunteer-record-system.onrender.com`。

一般 JSON 回應格式：

```json
{
  "success": true,
  "message": "成功",
  "data": {}
}
```

失敗時 `success` 為 `false`，`data` 為 `null`，HTTP status 會依錯誤類型回傳 `400`、`404`、`409` 或 `500`。

## 學生

| Method | Path | 用途 |
|---|---|---|
| GET | `/api/volunteers` | 取得全部學生與座位 |
| GET | `/api/seat-periods` | 取得資料庫中的學期名稱與座位配置 |
| GET | `/api/volunteer/{name}` | 依姓名取得學生 |
| POST | `/api/volunteer` | 新增學生 |
| DELETE | `/api/volunteer/{id}` | 刪除沒有時數紀錄的學生 |
| PATCH | `/api/volunteer/{id}/name` | 修改姓名 |
| PATCH | `/api/volunteer/{id}/age` | 修改年齡／年級資料 |
| PATCH | `/api/volunteer/{id}/birthday` | 修改生日（月日可同時清空） |
| PATCH | `/api/volunteer/{id}/seat/{period}` | 新增、修改或清除指定學期座位 |

新增學生範例：

```json
{
  "educationLevel": "ELEMENTARY_SCHOOL",
  "name": "王小明",
  "age": 9,
  "birthdayMonth": 3,
  "birthdayDay": 15,
  "seats": [
    {
      "period": "YEAR_114_SECOND_SEMESTER",
      "seat": {
        "row": 1,
        "col": 2
      }
    }
  ]
}
```

清除座位時，傳入：

```json
{
  "row": null,
  "col": null
}
```

生日月份與日期可同時設為 `null` 表示未填；填寫時月份需為 1–12、日期需為 1–31。更新生日的請求格式與新增學生中的兩個欄位相同。

## 座位學期設定

`GET /api/seat-periods` 會依 `displayOrder` 回傳目前連線資料庫中的學期。新增學期或調整座位版型時，修改該資料庫的 `seat_period` 資料即可；本機後端讀本機 PostgreSQL，正式後端讀 Neon，兩邊設定互不影響。

每筆設定包含：

| 欄位 | 用途 |
|---|---|
| `id` | 穩定識別碼；學生座位資料以此值關聯 |
| `display_name_zh_tw` / `display_name_en` | 中文與英文顯示名稱 |
| `min_row` / `max_row` | 座位列範圍 |
| `min_col` / `max_col` | 座位欄範圍 |
| `podium_direction` | 講台方向：`TOP`、`BOTTOM`、`LEFT` 或 `RIGHT` |
| `display_order` | 前端顯示順序，需唯一 |

例如新增 116 上學期設定：

```sql
INSERT INTO seat_period (
    id, display_name_zh_tw, display_name_en,
    min_row, max_row, min_col, max_col,
    podium_direction, display_order
) VALUES (
    'YEAR_116_FIRST_SEMESTER', '116上', 'Year 116 - First Semester',
    0, 6, 1, 3,
    'LEFT', 5
);
```

新增後重新載入頁面即可看到學期選項，不需修改或重新建置前後端。需要在本機與 Neon 都提供該學期時，請分別在兩個資料庫執行設定 SQL。

## 活動

| Method | Path | 用途 |
|---|---|---|
| GET | `/api/activities` | 取得活動與類型顏色 |
| POST | `/api/activity` | 新增活動 |
| DELETE | `/api/activity/{id}` | 刪除活動 |
| PATCH | `/api/activity/{id}/name` | 修改活動名 |
| PATCH | `/api/activity/{id}/default-type` | 修改預設類型 |
| PUT | `/api/activities/order` | 更新同一類型內的活動順序 |
| PATCH | `/api/activity-types/{defaultType}/color` | 修改類型標籤色 |

新增活動：

```json
{
  "name": "數學教學",
  "defaultType": "TEACHING"
}
```

排序活動：

```json
{
  "defaultType": "TEACHING",
  "activityIds": [3, 1, 8]
}
```

## 時數紀錄

| Method | Path | 用途 |
|---|---|---|
| POST | `/api/hour-record` | 為多位學生建立各自獨立的時數紀錄 |
| GET | `/api/hour-records?offset=0&limit=20` | 分頁取得登錄歷史 |
| GET | `/api/hour-records/count` | 取得紀錄總筆數 |
| POST | `/api/hour-records/delete` | 批次刪除紀錄 |
| GET | `/api/hour-records/export` | 下載 Excel 資料備份 |
| GET | `/api/record-settings/default-year` | 取得預設年份 |
| PATCH | `/api/record-settings/default-year` | 修改預設年份 |

建立時數紀錄：

```json
{
  "activityId": 1,
  "activityType": "TEACHING",
  "activityDate": "2026-07-15",
  "hours": 1.5,
  "note": "複習分數",
  "volunteerIds": [1001, 1002]
}
```

後端會為每個 `volunteerId` 各新增一筆 `hour_record`。

批次刪除：

```json
{
  "ids": [10, 11, 12]
}
```

## 當日活動

| Method | Path | 用途 |
|---|---|---|
| POST | `/api/daily-activity` | 依日期新增或更新當日活動 |
| GET | `/api/daily-activities?offset=0&limit=20` | 分頁取得當日活動 |
| GET | `/api/daily-activities/count` | 取得總筆數 |
| POST | `/api/daily-activities/delete` | 依日期批次刪除 |

```json
{
  "activityDate": "2026-07-15",
  "description": "戶外教學"
}
```

## 統計

| Method | Path | 用途 |
|---|---|---|
| GET | `/api/summary/volunteer-hours` | 學生教學、互動及其他時數摘要 |
| GET | `/api/summary/volunteer-hours/{volunteerId}` | 單一學生的活動與最近紀錄 |
| GET | `/api/summary/daily-hours` | 每日所有學生總時數與當日活動 |
| GET | `/api/summary/activity-rankings` | 各活動時數最高的學生 |

## Enum

活動類型：

```text
TEACHING
COMPANION_READING
PLAY
DAILY_INTERACTION
PASSIVE
```

學生教育階段：

```text
KINDERGARTEN
ELEMENTARY_SCHOOL
JUNIOR_HIGH_SCHOOL
SENIOR_HIGH_SCHOOL
ADULT
```

目前新增學生流程只實作 `ELEMENTARY_SCHOOL` 與 `JUNIOR_HIGH_SCHOOL` 的編號。

座位時期：

```text
由 `seat_period` 資料表管理
```

## PWA 離線與同步

前端會在本機瀏覽器以 IndexedDB 保存待同步操作，並快取核心頁面所需資料。離線時可查看最近一次快照、登錄時數、儲存當日活動與修改座位；本機摘要會先反映待同步輸入。刪除學生、活動或批次刪除紀錄仍需連線。

有待同步資料時，頁面右上角會顯示橘色驚嘆號與待上傳筆數。連線恢復或重新開啟頁面時會自動重試，也可點擊按鈕手動同步。若伺服器拒絕某筆資料，資料會保留在佇列，按鈕提示同步錯誤。

時數建立、當日活動儲存與座位修改請求可帶以下標頭；未帶時由後端產生預設值：

| Header | 用途 |
|---|---|
| `X-Offline-Operation-Id` | UUID 操作識別碼；避免時數紀錄重試重複新增 |
| `X-Client-Modified-At` | ISO 8601 時間；座位與當日活動依此採最後操作優先 |

離線資料依瀏覽器網站來源隔離。本機的 `127.0.0.1` 操作只會同步至本機後端／PostgreSQL；正式網站操作只會同步至 Render 後端／Neon，兩者不會互相傳送。

### 資料庫 migration

先執行 `backend/sql/create_seat_period.sql`，再執行 `backend/sql/add_offline_sync_support.sql`。若前一個 migration 已執行，只需執行新的離線同步 migration。兩個資料庫都要分別套用；migration 會保留既有時數、每日活動與座位資料，並建立同步用識別欄位與刪除時間紀錄。請勿在 `create_seat_period.sql` 之後再執行舊的 `expand_volunteer_seat_row_range.sql`。
