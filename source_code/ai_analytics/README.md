# Phân hệ AI Analytics và tự động hóa báo cáo
## Tích hợp Gemini API, Data Warehouse và giao diện Streamlit
### Hệ thống GTD Tourism & Aviation Risk Business Intelligence

Tài liệu này hướng dẫn chi tiết về cấu trúc, cách cấu hình, thực thi và kiểm thử phân hệ **AI Analytics** (`ai_analytics/`), kết hợp mô hình ngôn ngữ lớn **Google Gemini API** (`gemini-3.1-flash-lite`) với kho dữ liệu **GTD_Tourism_DW (Microsoft SQL Server)** để tự động hóa tóm tắt quản trị, phân tích biến động xu hướng và hỏi đáp dữ liệu bằng ngôn ngữ tự nhiên (Text-to-SQL an toàn).

---

## 1. Mục tiêu và năng lực của phân hệ

1. **Tự động hóa tóm tắt quản trị (Executive Summary & Trend Explanation)**:
   * Tự động trích xuất các chỉ số vĩ mô từ Data Warehouse (khớp 100% với 3 trang Dashboard Power BI).
   * Gửi ngữ cảnh số liệu sang Gemini API để sinh báo cáo điều hành, chỉ ra các phát hiện cốt lõi, xu hướng theo thập kỷ và cảnh báo rủi ro an ninh ngành du lịch - hàng không.
2. **Kiểm chứng dữ liệu chống suy diễn (Data Grounding & Auditability)**:
   * Mọi nhận định của AI đều gắn liền với số liệu gốc từ DW.
   * Toàn bộ nội dung sinh ra được lưu trữ vào bảng `data_warehouse.AI_Analytics_Insights` kèm theo cột `SourceMetricsJSON` để đối soát minh bạch từng con số.
3. **Hỏi đáp dữ liệu tự nhiên qua giao diện web (Natural Language Q&A / Text-to-SQL)**:
   * Người dùng nhập câu hỏi phân tích bằng tiếng Việt hoặc tiếng Anh.
   * AI tự động chuyển câu hỏi thành truy vấn T-SQL chuẩn Star Schema, truy vấn trực tiếp vào database và hiển thị kết quả 3 lớp:
     $$\text{Câu hỏi người dùng} \longrightarrow \text{SQL đã kiểm duyệt} \longrightarrow \text{Bảng dữ liệu thực tế} \longrightarrow \text{Giải thích của AI}$$
4. **Cơ chế bảo vệ và kiểm soát an toàn (SQL Guardrail)**:
   * Bộ lọc biểu thức chính quy (Regex) nghiêm ngặt chỉ cho phép các lệnh đọc dữ liệu (`SELECT`, `WITH`).
   * Chặn hoàn toàn mọi câu lệnh sửa đổi hoặc phá hoại (`DROP`, `DELETE`, `UPDATE`, `INSERT`, `ALTER`, `TRUNCATE`, `EXEC`).
   * Giới hạn kết quả tối đa 200 dòng để chống quá tải bộ nhớ.

---

## 2. Kiến trúc vận hành phân hệ AI

```mermaid
sequenceDiagram
    autonumber
    actor User as Người dùng / Chuyên viên BI
    participant Web as Giao diện Streamlit (app_streamlit.py)
    participant Guard as Bộ lọc Guardrail (db_connector.py)
    participant LLM as Google Gemini API (llm_client.py)
    participant DW as SQL Server (GTD_Tourism_DW)

    rect rgb(240, 248, 255)
    Note over User, DW: Luồng 1: Xem báo cáo tóm tắt và đối soát số liệu (Tab 1)
    User->>Web: Mở Tab 1 (AI Summary & Trend Analysis)
    Web->>DW: Truy vấn bảng AI_Analytics_Insights lấy các bản ghi mới nhất
    DW-->>Web: Trả về GeneratedContent & SourceMetricsJSON
    Web-->>User: Hiển thị báo cáo quản trị + Nút "Verify Source Metrics JSON"
    end

    rect rgb(255, 250, 240)
    Note over User, DW: Luồng 2: Hỏi đáp ngôn ngữ tự nhiên - Text-to-SQL (Tab 2)
    User->>Web: Nhập câu hỏi (vd: "Top 5 quốc gia có số vụ khủng bố du lịch cao nhất?")
    Web->>LLM: Gửi Schema Context + Câu hỏi để sinh T-SQL
    LLM-->>Web: Trả về câu SQL thô
    Web->>Guard: Kiểm duyệt Guardrail (Chặn DROP, DELETE, ghi/xóa)
    Guard-->>Web: SQL hợp lệ & an toàn (Read-only SELECT)
    Web->>DW: Thực thi SQL trên GTD_Tourism_DW
    DW-->>Web: Trả về DataFrame kết quả thực tế
    Web->>LLM: Gửi kết quả dữ liệu thật nhờ AI giải thích
    LLM-->>Web: Trả về bài phân tích & insight
    Web-->>User: Hiển thị trọn bộ: Câu lệnh SQL -> Bảng dữ liệu thật -> Phân tích của AI
    end
```

---

## 3. Cấu trúc thư mục `ai_analytics/`

```text
ai_analytics/
├── README.md                           # Tài liệu hướng dẫn phân hệ (tài liệu này)
├── requirements.txt                    # Danh sách thư viện Python (streamlit, google-genai, pyodbc, pandas, dotenv)
├── .env.example                        # Mẫu cấu hình biến môi trường
├── .env                                # Tệp biến môi trường thực tế (chứa API Key và cấu hình kết nối DB)
├── sql/
│   └── create_ai_insights_table.sql    # DDL tạo bảng data_warehouse.AI_Analytics_Insights
└── python/
    ├── config.py                       # Đọc biến môi trường và Schema Context định nghĩa 8 bảng DW
    ├── db_connector.py                 # Lớp DatabaseConnector kết nối SQL Server và bộ lọc an toàn Guardrail
    ├── dashboard_metrics.py            # Tổng hợp các truy vấn T-SQL tính sẵn số liệu khớp 100% với Power BI
    ├── data_extractor.py               # Lớp GTDDataExtractor đóng gói payload dữ liệu gửi sang LLM
    ├── llm_client.py                   # Client gọi Gemini API (google-genai) có timeout 30s và model fallback
    ├── prompt_templates.py             # Bộ 4 mẫu prompt chuyên sâu chống suy diễn (grounding)
    ├── pipeline_runner.py              # Script chạy batch sinh báo cáo AI tự động lưu vào SQL Server
    └── app_streamlit.py                # Ứng dụng web dashboard tương tác 2 tab
```

---

## 4. Hướng dẫn cài đặt và cấu hình từng bước

### Bước 1: Khởi tạo bảng lưu trữ trong SQL Server
Mở **SSMS**, kết nối tới database `GTD_Tourism_DW` và chạy tệp:
```text
sql/create_ai_insights_table.sql
```
Lệnh này sẽ tạo bảng `data_warehouse.AI_Analytics_Insights` với cấu trúc:
* `InsightID` (INT IDENTITY PRIMARY KEY)
* `InsightType` (NVARCHAR: `EXECUTIVE_SUMMARY` hoặc `TREND_EXPLANATION`)
* `FilterContext` (NVARCHAR: mô tả lát cắt số liệu)
* `SourceMetricsJSON` (NVARCHAR(MAX): chuỗi JSON chứa toàn bộ dữ liệu nguồn từ DW để đối soát)
* `GeneratedContent` (NVARCHAR(MAX): bài phân tích do Gemini sinh ra)
* `ModelName` (NVARCHAR: model Gemini được sử dụng)
* `LatencyMs` (INT: độ trễ gọi API tính bằng mili-giây)
* `GeneratedAt` (DATETIME: thời điểm sinh báo cáo)

---

### Bước 2: Thiết lập môi trường ảo Python và cài thư viện
Mở **PowerShell** tại thư mục `ai_analytics/` và chạy các lệnh:

```powershell
# 1. Tạo môi trường ảo
python -m venv .venv

# 2. Kích hoạt môi trường ảo
.\.venv\Scripts\Activate.ps1

# 3. Cài đặt các thư viện phụ thuộc
pip install -r requirements.txt
```

---

### Bước 3: Cấu hình biến môi trường (`.env`)
Tạo tệp `.env` ngay tại thư mục `ai_analytics/` (hoặc sao chép từ `.env.example`) và điền đầy đủ thông tin:

```env
# 1. Cấu hình kết nối SQL Server
GTD_DB_SERVER=127.0.0.1
GTD_DB_NAME=GTD_Tourism_DW
GTD_DB_DRIVER=ODBC Driver 17 for SQL Server
DB_USER=sa
DB_PASSWORD='YourPasswordHere'
DB_TRUSTED_CONNECTION=yes

# 2. Cấu hình Gemini API (Google GenAI)
GEMINI_API_KEY=YOUR_GEMINI_API_KEY
GEMINI_MODEL=gemini-3.1-flash-lite
GEMINI_FALLBACK_MODELS=gemini-3.5-flash-lite,gemini-flash-lite-latest
```

> [!TIP]
> Nên sử dụng `GTD_DB_SERVER=127.0.0.1` thay vì `localhost` để tránh hiện tượng Windows phân giải IPv6 (`::1`) gây ra độ trễ hoặc lỗi timeout khi kết nối qua ODBC Driver.

---

## 5. Quy trình vận hành và thực thi hệ thống

### Cách 1: Chạy luồng batch sinh insights tự động (Command Line)
Khi quy trình ETL SSIS vừa nạp dữ liệu mới vào Data Warehouse, bạn có thể chạy script này để AI tự động cập nhật báo cáo tóm tắt:

```powershell
python python/pipeline_runner.py
```
* **Tiến trình thực hiện**:
  1. Trích xuất chỉ số vĩ mô và xu hướng biến động từ `GTD_Tourism_DW`.
  2. Nạp vào prompt chuyên gia BI và gửi tới Gemini API (`gemini-3.1-flash-lite`).
  3. Lưu trọn vẹn văn bản phân tích và JSON đối soát vào bảng `data_warehouse.AI_Analytics_Insights`.
  4. Màn hình console thông báo: `Inserted insight ID: ... with latency ... ms`.

---

### Cách 2: Khởi chạy giao diện web dashboard tương tác (Streamlit)
Chạy lệnh sau trong PowerShell (đã kích hoạt `.venv`):

```powershell
python -m streamlit run python/app_streamlit.py
```
* Sau 3–5 giây, trình duyệt web mặc định sẽ tự động mở trang:
  ```text
  http://localhost:8501
  ```
* Ứng dụng sẽ tiếp tục chạy nền để bạn tương tác. Khi cần dừng ứng dụng, quay lại PowerShell và bấm **`Ctrl + C`**.

---

## 6. Hướng dẫn chi tiết 2 tab trên giao diện web

### Tab 1: AI Summary & Trend Analysis
* **Xem các bản báo cáo AI sẵn có:** Tự động nạp các bản ghi phân tích mới nhất từ bảng `AI_Analytics_Insights` trong database.
* **Nút `Refresh AI Insights`:** Nhấp vào nút này nếu muốn kích hoạt pipeline trích xuất số liệu DW và gọi Gemini API sinh bản phân tích mới nhất ngay lập tức.
* **Tính năng `Verify Source Metrics JSON` (Minh chứng đối soát):** 
  * Mỗi khối phân tích đều có nút popover này.
  * Khi bấm vào, một hộp thoại JSON bung ra hiển thị toàn bộ các chỉ số gốc được trích xuất từ Data Warehouse tại thời điểm sinh báo cáo.
  * Bạn có thể đối chiếu trực tiếp từng con số (ví dụ: tổng 181.691 sự cố, 935.738 thương vong, tỷ lệ thành công 88,96%) với các thẻ KPI trên Power BI để khẳng định AI **không tự suy diễn số liệu (Hallucination-free)**.

---

### Tab 2: Natural Language Q&A (Text-to-SQL an toàn)
* **Giao diện đặt câu hỏi:** Người dùng nhập câu hỏi bất kỳ bằng tiếng Việt hoặc tiếng Anh vào ô *Analytical Question*.
* **Một số câu hỏi mẫu đề xuất để demo:**
  * `Top 5 countries with the highest tourism incidents between 2010 and 2017?`
  * `Top 5 quốc gia có số lượng người thiệt mạng nhiều nhất trong giai đoạn 2000 đến 2017?`
  * `What are the top 3 attack types targeting private citizens and property?`
  * `Thống kê số vụ việc và tổng thương vong theo từng mùa du lịch (TourismSeason)?`
* **Quy trình 3 lớp hiển thị khi bấm `Analyze`:**
  1. **Generated & Validated SQL:** Hiển thị khối mã T-SQL được Gemini sinh ra (đã được lọc qua bộ kiểm duyệt an toàn Guardrail).
  2. **Verified Query Results:** Bảng dữ liệu thực tế được truy vấn trực tiếp từ `GTD_Tourism_DW`.
  3. **AI Explanation:** Lời giải thích, nhận định xu hướng và cảnh báo rủi ro súc tích do AI phân tích từ kết quả truy vấn.

---

## 7. Cơ chế bảo mật và kiểm soát an toàn (Guardrail)

Phân hệ được thiết kế phòng thủ nhiều lớp nhằm bảo vệ an toàn tuyệt đối cho cơ sở dữ liệu:

1. **Bộ lọc từ khóa nguy hiểm (`FORBIDDEN_SQL_PATTERN`):**
   * Tự động quét và từ chối ngay lập tức nếu truy vấn chứa các từ khóa ghi, xóa hoặc can thiệp cấu trúc:
     `INSERT`, `UPDATE`, `DELETE`, `DROP`, `ALTER`, `TRUNCATE`, `EXEC`, `EXECUTE`, `MERGE`, `CREATE`, `GRANT`, `REVOKE`, `XP_`, `SP_`.
2. **Chặn tấn công SQL Injection nhiều lệnh (Multi-statement):**
   * Chặn hoàn toàn ký tự chấm phẩy `;` phân tách nhiều lệnh, ký tự chú thích SQL `--`, `/* */`.
   * Bắt buộc câu lệnh phải bắt đầu bằng `SELECT` hoặc `WITH` (CTE).
3. **Giới hạn số dòng trả về (`Fetch Limit`):**
   * Mọi câu truy vấn Text-to-SQL chỉ được phép đọc tối đa **200 dòng** (`max_rows=200`), tránh nguy cơ quá tải bộ nhớ trình duyệt hoặc thắt cổ chai đường truyền mạng.

---

## 8. Cẩm nang xử lý sự cố thường gặp (Troubleshooting)

| Tình huống lỗi | Nguyên nhân khả dĩ | Cách khắc phục |
| :--- | :--- | :--- |
| **`TCP Provider: Timeout error [258] / Login timeout expired`** | Cấu hình server dùng `localhost` bị Windows phân giải sang IPv6 (`::1`) chậm. | Đổi trong file `.env`: `GTD_DB_SERVER=127.0.0.1` hoặc `.` rồi chạy lại. |
| **`GEMINI_API_KEY is missing in environment variables`** | Tệp `.env` chưa có khóa API hoặc tên biến môi trường bị sai. | Mở file `.env`, kiểm tra biến `GEMINI_API_KEY` đã được điền khóa API hợp lệ và không chứa khoảng trắng thừa. |
| **Lỗi `429 Resource has been exhausted` hoặc `503 Service Unavailable`** | Gemini API bị nghẽn tải hoặc hết hạn mức tạm thời trên model chính. | Hệ thống đã tích hợp sẵn cơ chế **Model Fallback** tự động chuyển sang `gemini-3.5-flash-lite` hoặc `gemini-flash-lite-latest` được khai báo trong `.env`. |
| **`Invalid object name 'data_warehouse.AI_Analytics_Insights'`** | Chưa khởi tạo bảng lưu trữ trong cơ sở dữ liệu `GTD_Tourism_DW`. | Mở SSMS và thực thi tệp [sql/create_ai_insights_table.sql](sql/create_ai_insights_table.sql). |
| **Query contains forbidden write or administrative SQL keywords** | Câu hỏi trong Tab 2 kích hoạt câu lệnh có từ khóa cấm hoặc người dùng cố tình kiểm thử lệnh phá hoại (vd: `Xóa bảng...`). | Đây là tính năng bảo vệ an toàn Guardrail hoạt động chính xác. Hãy chuyển sang câu hỏi phân tích dữ liệu dạng thống kê (`SELECT`). |
| **Streamlit báo `Address already in use`** | Đang có một phiên bản Streamlit khác chạy trên cổng 8501. | Chỉ định cổng khác khi chạy lệnh:<br>`python -m streamlit run python/app_streamlit.py --server.port 8502` |

---

> [!NOTE]
> Phân hệ AI Analytics đã được tích hợp hoàn chỉnh và đồng bộ 100% với toàn bộ hệ thống Data Warehouse `GTD_Tourism_DW` và báo cáo Power BI, sẵn sàng phục vụ thuyết trình seminar và nghiệm thu đồ án.
