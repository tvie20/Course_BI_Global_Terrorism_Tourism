# Hệ thống Business Intelligence và phân hệ AI Analytics
## Phân tích rủi ro an ninh điểm đến và hạ tầng hàng không - du lịch (`GTD_Tourism_DW`)

Dự án Business Intelligence (BI) toàn diện phân tích dữ liệu lịch sử sự cố an ninh toàn cầu (**Global Terrorism Database - GTD**) giai đoạn 1970–2017 nhằm đánh giá rủi ro, hỗ trợ ra quyết định an ninh cho ngành **du lịch và hạ tầng hàng không**. Hệ thống bao gồm kho dữ liệu Data Warehouse (Star Schema), quy trình tự động hóa ETL (SSIS & SQL Agent Job), hệ thống báo cáo phân tích trực quan (Power BI) và phân hệ trí tuệ nhân tạo (Gemini API & Streamlit).

### Thông tin nhóm thực hiện
**Nhóm 10:**
* **23120374** – Văn Công Tính
* **23120402** – Cao Thị Tú Vi
* **23120417** – Dương Trần Anh Tú

---

## Mục lục
1. [Giới thiệu dự án và kiến trúc](#1-giới-thiệu-dự-án-và-kiến-trúc)
2. [Cấu trúc thư mục dự án](#2-cấu-trúc-thư-mục-dự-án)
3. [Yêu cầu hệ thống và hướng dẫn cấu hình](#3-yêu-cầu-hệ-thống-và-hướng-dẫn-cấu-hình)
4. [Hướng dẫn sử dụng và vận hành hệ thống](#4-hướng-dẫn-sử-dụng-và-vận-hành-hệ-thống)
5. [Đối soát số liệu và xử lý sự cố thường gặp](#5-đối-soát-số-liệu-và-xử-lý-sự-cố-thường-gặp)
6. [Thông tin nhóm thực hiện](#6-thông-tin-nhóm-thực-hiện)

---

## 1. Giới thiệu dự án và kiến trúc

### 1.1. Bối cảnh và mục tiêu
* **Nguồn dữ liệu**: Dữ liệu khủng bố toàn cầu GTD do Trung tâm START (Đại học Maryland, Hoa Kỳ) thu thập. Tệp dữ liệu chuẩn hóa của dự án `globalterrorismdb_0718dist.csv` (~104 MB) gồm **181.691** bản ghi và **136** trường thông tin (135 trường gốc cộng cột `LastModifiedDate` phục vụ ETL).
  * 👉 **[Tải tệp dữ liệu tại đây (Google Drive)](https://drive.google.com/drive/folders/1da5QCdb7scD9cs6o1D_Wv__1cOnuLoSH?usp=sharing)**
* **Mô hình dữ liệu (Star Schema)**: Xây dựng trên Microsoft SQL Server gồm:
  * **1 bảng Fact**: `data_warehouse.Fact_Terrorism_Incident` (độ mịn: 1 dòng / 1 sự cố thực tế).
  * **7 bảng Dimension**: `Dim_Date`, `Dim_Location`, `Dim_Target`, `Dim_Attack`, `Dim_Weapon`, `Dim_Perpetrator`, `Dim_Nationality`.
* **Phân hệ phân tích và tự động hóa**:
  * **SSIS & SQL Server Agent**: Tích hợp, làm sạch, kiểm soát chất lượng (16 Data Quality rules) và tự động hóa nạp dữ liệu theo lịch hằng tuần. Package có sẵn cơ chế cửa sổ thời gian `(LSET, CET]` cho Incremental Load; hỗ trợ nạp hai pha (nạp đến một ngày cắt, rồi nạp phần mới và phần cập nhật) – xem mục 4.2.
  * **Power BI**: 4 trang Dashboard tích hợp tập trung trong tệp `GTD_Tourism_SemanticModel.pbix` (3 trang phân tích nghiệp vụ du lịch - hàng không và 1 trang giám sát vận hành quy trình ETL).
  * **AI Analytics**: Tích hợp Google Gemini API phục vụ tự động tóm tắt quản trị, giải thích biến động và hỏi đáp dữ liệu ngôn ngữ tự nhiên (Text-to-SQL).

### 1.2. Sơ đồ kiến trúc tổng thể
```mermaid
flowchart TD
    CSV["Tệp nguồn CSV<br>(181,691 dòng)"] -->|Fast Load Bulk Insert| STG["staging.gtd_raw<br>(Bảng đệm thô)"]
    STG --> VIEW["dbo.vw_Source_GTD<br>(Làm sạch, chuẩn hóa)"]
    VIEW --> SSIS["SSIS Pipeline (Package.dtsx)<br>Điều phối bởi SQL Agent Job"]
    SSIS --> DW[("Data Warehouse (Star Schema)<br>Fact_Terrorism_Incident + 7 Dim")]
    SSIS -.->|Ghi vết vận hành| LOG[("dbo.ETL_Execution_Log")]

    DW --> PBI["Hệ thống Báo cáo Power BI tập trung<br>(GTD_Tourism_SemanticModel.pbix)<br>- 3 Dashboard phân tích nghiệp vụ<br>- 1 Dashboard giám sát vận hành ETL"]
    LOG --> PBI
    DW --> AI["Phân hệ AI Analytics<br>(Streamlit + Gemini API)"]
```

---

## 2. Cấu trúc thư mục dự án

```text
3. Bonus/
├── README.md                           # Tài liệu tổng quan dự án và HDSD (tài liệu này)
├── Nhom10_report.pdf                          # Báo cáo đồ án chi tiết (đầy đủ các chương mục)
├── Nhom10_slide_demo.html              # Bộ slide thuyết trình dạng HTML (mở bằng trình duyệt, dùng kèm thư mục slide_img/)
├── slide_img/                          # Ảnh chụp các trang Power BI dùng trong slide
├── GTD_Tourism_SemanticModel.pbix       # File Power BI tập trung (3 dashboard phân tích + 1 dashboard giám sát ETL)
├── sql_script/
│   ├── 01_init_gtd_tourism_dw.sql      # Script tạo CSDL GTD_Tourism_DW, Staging, View, Star Schema và Logging
│   ├── 02_init_dq_and_kpi.sql          # Script khởi tạo khung Data Quality (16 rules) & Configurable KPI (8 KPIs) trong DW
│   ├── 03_create_job_gtd_etl.sql       # Script tạo Job tự động hóa trên SQL Server Agent
│   └── 04_test.sql                     # Script kiểm thử và đối soát toàn diện phục vụ nghiệm thu và demo
└── source_code/
    ├── GTD_Tourism_ETL/                # Dự án SSIS ETL
    │   ├── globalterrorismdb_0718dist.csv  # Tệp dữ liệu nguồn đặt tại đây (~104 MB, tải từ Google Drive)
    │   ├── GTD_Tourism_ETL.slnx        # Solution mở trên Visual Studio
    │   ├── GTD_Tourism_ETL.dtproj      # Project SSIS
    │   └── Package.dtsx                # Gói SSIS điều phối toàn bộ luồng nạp dữ liệu
    └── ai_analytics/                   # Phân hệ AI Analytics và Text-to-SQL
        ├── README.md                   # Tài liệu hướng dẫn chuyên sâu phân hệ AI
        ├── requirements.txt            # Thư viện Python phụ thuộc
        ├── .env.example                # Mẫu cấu hình; sao chép thành .env rồi điền thông tin
        ├── sql/create_ai_insights_table.sql # Script tạo bảng lưu trữ AI Insights
        └── python/
            ├── pipeline_runner.py      # Script chạy batch sinh phân tích tóm tắt lưu vào DW
            ├── app_streamlit.py        # Ứng dụng web dashboard tương tác 2 tab
            └── config.py, data_extractor.py, dashboard_metrics.py, llm_client.py, prompt_templates.py, db_connector.py  # Module hỗ trợ
```

---

## 3. Yêu cầu hệ thống và hướng dẫn cấu hình

### 3.1. Yêu cầu phần mềm
* **Cơ sở dữ liệu**: Microsoft SQL Server (2017 trở lên) và SQL Server Management Studio (SSMS).
* **Công cụ ETL**: Visual Studio (2019/2022) kèm tiện ích mở rộng *SQL Server Integration Services Projects*.
* **Công cụ báo cáo**: Microsoft Power BI Desktop.
* **Môi trường AI**: Python 3.10 hoặc 3.11 (kèm kết nối Internet gọi Gemini API).

### 3.2. Cấu hình cơ sở dữ liệu (SQL Server)
1. Mở SSMS, mở và thực thi lần lượt các tệp script trong thư mục `sql_script/`:
   * [sql_script/01_init_gtd_tourism_dw.sql](sql_script/01_init_gtd_tourism_dw.sql): Khởi tạo database `GTD_Tourism_DW`, schemas, bảng staging, view, 8 bảng Star Schema và bảng log `dbo.ETL_Execution_Log`.
   * [sql_script/02_init_dq_and_kpi.sql](sql_script/02_init_dq_and_kpi.sql): Tinh chỉnh CSDL, khởi tạo khung Data Quality (16 rules), Configurable KPIs (8 định nghĩa Version 1) và thủ tục áp rule.
   * [sql_script/03_create_job_gtd_etl.sql](sql_script/03_create_job_gtd_etl.sql): (Tùy chọn) Khởi tạo SQL Server Agent Job `JOB_GTD_Tourism_ETL_Incremental` tự động hóa định kỳ.
   * [source_code/ai_analytics/sql/create_ai_insights_table.sql](source_code/ai_analytics/sql/create_ai_insights_table.sql): Khởi tạo bảng lưu trữ `data_warehouse.AI_Analytics_Insights`.

### 3.3. Cấu hình tệp dữ liệu và dự án SSIS
1. Tải tệp `globalterrorismdb_0718dist.csv` từ link Google Drive và đặt vào thư mục:
   ```text
   source_code/GTD_Tourism_ETL/globalterrorismdb_0718dist.csv
   ```
2. Mở solution [source_code/GTD_Tourism_ETL/GTD_Tourism_ETL.slnx](source_code/GTD_Tourism_ETL/GTD_Tourism_ETL.slnx) trong Visual Studio, mở gói `Package.dtsx`:
   * Tại vùng **Connection Managers**, kiểm tra kết nối Flat File (`CONN_CSV`) trỏ đúng vào đường dẫn tệp CSV trên máy bạn.
   * Kiểm tra kết nối OLE DB (`CONN_DDS`) trỏ đúng vào SQL Server instance của máy bạn (bấm *Test Connection* báo thành công).

### 3.4. Cấu hình phân hệ AI Analytics
Trong `source_code/ai_analytics/`, sao chép `.env.example` thành `.env` (hoặc tạo mới) và thiết lập các tham số kết nối:
```env
GTD_DB_SERVER=127.0.0.1
GTD_DB_NAME=GTD_Tourism_DW
GTD_DB_DRIVER=ODBC Driver 17 for SQL Server
DB_USER=sa
DB_PASSWORD='YourPassword'
DB_TRUSTED_CONNECTION=yes
GEMINI_API_KEY=YOUR_GEMINI_API_KEY
GEMINI_MODEL=gemini-3.1-flash-lite
GEMINI_FALLBACK_MODELS=gemini-3.5-flash-lite,gemini-flash-lite-latest
```

---

## 4. Hướng dẫn sử dụng và vận hành hệ thống

### 4.1. Thực thi quy trình ETL nạp dữ liệu vào kho (Data Warehouse)
Bạn có thể chạy quy trình ETL theo một trong hai cách:

* **Cách 1: Chạy trực tiếp từ Visual Studio**
  * Mở gói [Package.dtsx](source_code/GTD_Tourism_ETL/Package.dtsx) trong Visual Studio, nhấn **Start (F5)**.
  * Control Flow thực thi tuần tự (mỗi bước chỉ chạy khi bước trước **Success**):

    | # | Task trong `Package.dtsx` | Việc làm |
    | :-: | :--- | :--- |
    | 1 | `SQL_LOG_START` | Ghi một dòng `RUNNING` vào `dbo.ETL_Execution_Log`, lấy `LogID` |
    | 2 | `EST_TRUNCATE_STAGING` | `TRUNCATE TABLE staging.gtd_raw` |
    | 3 | `DFT_CSV_TO_STAGING` | Nạp 181.691 dòng CSV vào staging (Fast Load) |
    | 4 | `SQL_APPLY_DQ_RULES` | `EXEC dbo.usp_ETL_Apply_DQ_Rules` – áp 16 rule, cách ly dòng lỗi vào `dbo.bad_data` |
    | 5 | `INITIAL_LSET_CET` | Đọc mốc vào biến `User::var_LSET`, `User::var_CET` |
    | 6 | `SEQ_LOAD_DIMENSIONS` | 7 Data Flow Dimension chạy **song song** (không có ràng buộc thứ tự bên trong container) |
    | 7 | `DFT_FACT_TERRORISM_INCIDENT` | 6 Lookup lấy khóa đại diện, `LKP_FACT_UPSERT` theo `EventID` (đã có → update, chưa có → insert) |
    | 8 | `SQL_LOG_SUCCESS` | Cập nhật log `SUCCESS`, số dòng extract / insert / update |
    | 9 | `UPDATE_LSET` | Ghi mốc vào `dbo.ETL_Metadata` |

    Khi có task lỗi, Event Handler `OnError` chạy `SQL_LOG_ERROR`: ghi `Status = 'FAILED'`, `FailedTaskName`, `ErrorMessage`.
* **Cách 2: Chạy tự động qua SQL Server Agent Job**
  * Bật dịch vụ **SQL Server Agent** (trạng thái RUNNING).
  * Mở và chạy script [sql_script/03_create_job_gtd_etl.sql](sql_script/03_create_job_gtd_etl.sql) để tạo job `JOB_GTD_Tourism_ETL_Incremental`. Script chạy trong một transaction (lỗi thì rollback) và tạo:

    | Thành phần | Cấu hình trong script |
    | :--- | :--- |
    | Job | `JOB_GTD_Tourism_ETL_Incremental`, owner = `SUSER_SNAME()` (tài khoản đang chạy script); xóa Job cũ cùng tên trước khi tạo |
    | Step | `Run_SSIS_GTD_Package`, subsystem `SSIS`, lệnh `/FILE "...\Package.dtsx" /CHECKPOINTING OFF /REPORTING E` |
    | Khi lỗi | `@on_fail_action = 2` (dừng Job, báo thất bại), `@retry_attempts = 0` (không tự chạy lại) |
    | Lịch | `Weekly_ETL_Schedule`: mỗi **Chủ nhật lúc 00:00**, bắt đầu từ 20/11/2026 |
    | Server | `(local)` |

  * **Lưu ý đường dẫn**: `@command` dùng tên ngắn 8.3 (`D:\US\BI\NHM~1\SEMINAR\350DE~1.BON\...`) vì SSIS Subsystem của Agent lỗi với ký tự tiếng Việt trong "Nhóm". Khi chuyển máy, sửa lại đường dẫn này (xem tên ngắn bằng lệnh `dir /x` trong cmd).
  * Chạy ngay không cần chờ lịch: SSMS $\rightarrow$ **SQL Server Agent** $\rightarrow$ **Jobs** $\rightarrow$ chuột phải vào job $\rightarrow$ **Start Job at Step...**. Kiểm tra kết quả ở **View History** và bảng `dbo.ETL_Execution_Log`.

### 4.2. Full Load và Incremental Load (LSET / CET)
* Mọi nguồn OLE DB trong Data Flow lọc theo cửa sổ thời gian: `WHERE LastModifiedDate > ? AND LastModifiedDate <= ?` (tham số là `var_LSET`, `var_CET`).
* `INITIAL_LSET_CET`: `SELECT LSET, CASE WHEN CET > LSET AND CET <= GETDATE() THEN CET ELSE GETDATE() END AS CET FROM dbo.ETL_Metadata WHERE PackageName = 'GTD_FULL_DDS_ETL';` (LSET đọc từ metadata; CET là mốc cắt do người vận hành đặt trong quá khứ, nếu không đặt thì lấy thời điểm hiện tại).
* `UPDATE_LSET`: `UPDATE dbo.ETL_Metadata SET LSET = ?, CET = '1970-01-01' WHERE PackageName = 'GTD_FULL_DDS_ETL';` (tham số `?` = `User::var_CET` của lần chạy vừa thành công; CET được reset để lần sau mặc định lấy thời điểm hiện tại).
* **Cách vận hành 2 lần chạy**: (1) *Nạp đầy đủ đến một ngày cắt trong quá khứ*: đặt `LSET = '1970-01-01'` và `CET = <ngày cắt>` trong `dbo.ETL_Metadata`, chạy package → chỉ các dòng có `LastModifiedDate` ≤ ngày cắt được nạp, sau đó LSET = ngày cắt. (2) *Nạp phần mới và phần cập nhật*: đặt `LSET` lùi lại một khoảng so với ngày cắt (để chồng lấn an toàn), để `CET = '1970-01-01'` → package lấy CET = hiện tại và nạp các dòng có `LastModifiedDate` trong `(LSET, CET]`; dòng mới được INSERT, dòng đã có được UPDATE theo EventID.
* **Nguồn của `LastModifiedDate`**: cột `LastModifiedDate` của file CSV được ánh xạ thẳng vào `staging.gtd_raw`. Nếu file nguồn có ngày hợp lệ thì dùng ngày đó để chia cửa sổ; nếu giá trị rỗng/`NA` (như file `globalterrorismdb_0718dist.csv` gốc) thì staging lấy `GETDATE()` lúc nạp, nên mọi dòng thuộc lần chạy hiện tại và package nạp đầy đủ.

### 4.3. Khám phá báo cáo phân tích nghiệp vụ trên Power BI
Mở tệp [GTD_Tourism_SemanticModel.pbix](GTD_Tourism_SemanticModel.pbix) bằng Power BI Desktop:
* **Cập nhật nguồn dữ liệu (nếu khác tên máy chủ)**: Vào *Transform data* $\rightarrow$ *Data source settings* $\rightarrow$ chọn nguồn SQL Server $\rightarrow$ bấm *Change Source...* và điền địa chỉ máy chủ của bạn (`127.0.0.1` hoặc `localhost` hoặc tên instance) $\rightarrow$ bấm *Apply changes* $\rightarrow$ nhấn *Refresh* trên thanh công cụ Home.
* **Trang 1: Overview & Seasonality**: Bức tranh vĩ mô 182K vụ việc, 936K thương vong, xu hướng giai đoạn 1970–2017, chu kỳ 4 mùa du lịch và bản đồ điểm nóng rủi ro toàn cầu.
* **Trang 2: Threat Actor, Weapon & Target**: Phân ngành mục tiêu du lịch/hàng không, cơ cấu vũ khí chất nổ, tương quan mức độ sát thương và tỷ lệ thành công của 15 tổ chức khủng bố hàng đầu.
* **Trang 3: Disruption & Hotspots**: Tỷ lệ sự cố kéo dài trên 24h, rủi ro không tặc, bắt cóc con tin và ma trận tác động theo quốc tịch du khách.

### 4.4. Giám sát vận hành ETL trên Power BI (Trang ETL Operations & Pipeline Monitoring)
Dashboard giám sát vận hành đã được **tích hợp tập trung ngay trong tệp [GTD_Tourism_SemanticModel.pbix](GTD_Tourism_SemanticModel.pbix)** (tại trang báo cáo thứ 4: **ETL Operations Monitoring**), kết nối trực tiếp đến bảng nhật ký `dbo.ETL_Execution_Log` để phục vụ đội ngũ kỹ sư dữ liệu và quản trị hệ thống:

* **Dải thẻ KPI tổng quan**:
  * `SUCCESS RATE`: Tỷ lệ phần trăm các phiên chạy thành công trên tổng số phiên.
  * `AVG EXECUTION TIME (s)`: Thời lượng xử lý trung bình của các phiên thành công.
  * `TOTAL ROWS INSERTED`: Tổng số lượng bản ghi đã được nạp vào bảng `Fact_Terrorism_Incident`.
  * `LATEST RUN STATUS`: Trạng thái tức thời của phiên chạy gần nhất, tự động đổi màu có điều kiện (xanh khi `SUCCESS`, đỏ cảnh báo khi `FAILED`).
* **Bộ lọc Dropdown Status**: Lọc nhanh danh sách các phiên chạy theo trạng thái (`SUCCESS` hoặc `FAILED`).
* **Biểu đồ tỷ lệ trạng thái (ETL Runs by Status)**: Biểu đồ vành khuyên (Donut chart) phân tích tỷ trọng giữa các phiên chạy ổn định và các phiên gặp sự cố.
* **Biểu đồ lưu lượng và thời gian thực thi (Batch Throughput vs. Execution Duration)**:
  * Trục hoành (X-axis): Sử dụng cột tính toán `Run Batch = "Run " & ETL_Execution_Log[LogID]` (được cấu hình sắp xếp bắt buộc theo cột số nguyên `LogID` tăng dần) nhằm giải quyết triệt để lỗi Power BI tự động gom nhóm các đợt chạy trong ngày của `Date Hierarchy`, hiển thị rõ ràng từng mẻ nạp độc lập (`Run 1`, `Run 2`...).
  * Trục tung cột bên trái: Thể hiện số dòng nạp vào bảng Fact qua trường `Rows Inserted` (`RowsFactInserted`).
  * Trục tung đường bên phải: Thể hiện thời lượng xử lý qua trường `Duration (s)` (`DurationSeconds`).
  * Hộp thoại chi tiết (Tooltips): Rê chuột vào từng cột để xem đầy đủ: thời điểm bắt đầu (`Start Time`), thời lượng (`Duration (s)`), trạng thái (`Status`), số dòng nạp (`Rows Inserted`) và số dòng trích xuất (`Rows Extracted`).
* **Bảng nhật ký chi tiết và cảnh báo lỗi (ETL Execution Audit Log & Error Alerts)**: Bảng chi tiết từng phiên chạy (`LogID`, `Execution Time`, `Duration (s)`, `Rows Inserted`, `Status`, `Failed Task`, `ErrorMessage`), tự động làm nổi bật dòng lỗi màu đỏ để giúp đội ngũ vận hành định vị chính xác khối tác vụ phát sinh sự cố và nguyên nhân chi tiết mà không cần mở SSMS hay tệp log hệ thống.

### 4.5. Sử dụng phân hệ AI Analytics và hỏi đáp tự nhiên (Streamlit)
1. Mở PowerShell tại thư mục `source_code/ai_analytics/`, tạo môi trường ảo nếu chưa có (`python -m venv .venv` rồi `pip install -r requirements.txt`) và kích hoạt:
   ```powershell
   .\.venv\Scripts\Activate.ps1
   ```
2. **Cập nhật báo cáo tóm tắt tự động (Batch)**:
   ```powershell
   python python/pipeline_runner.py
   ```
   *(Trích xuất số liệu từ DW, gọi Gemini API sinh phân tích và lưu vào bảng `AI_Analytics_Insights`)*.
3. **Mở giao diện web dashboard tương tác**:
   ```powershell
   python -m streamlit run python/app_streamlit.py
   ```
   * Trình duyệt tự động mở tại `http://localhost:8501`.
   * **Tab 1 (AI Summary & Trend Analysis)**: Đọc các bài tóm tắt điều hành, bấm nút *Verify Source Metrics JSON* để đối soát từng con số thực tế trích xuất từ DW.
   * **Tab 2 (Natural Language Q&A)**: Nhập câu hỏi bất kỳ bằng tiếng Việt hoặc tiếng Anh (ví dụ: *"Top 5 quốc gia có số vụ khủng bố du lịch cao nhất?"*), AI sẽ tự động sinh câu truy vấn SQL an toàn, truy vấn dữ liệu thật từ DW và giải thích kết quả.

---

## 5. Đối soát số liệu và xử lý sự cố thường gặp

### 5.1. Bảng đối soát số lượng bản ghi chuẩn (Benchmark)
Sau khi chạy ETL, mở SSMS và thực thi tệp [sql_script/04_test.sql](sql_script/04_test.sql) để kiểm tra:

| Bảng dữ liệu | Số dòng thực tế | Ý nghĩa kiểm toán |
| :--- | :---: | :--- |
| `staging.gtd_raw` | **181.691** | Nạp trọn vẹn 100% dữ liệu gốc từ CSV nguồn |
| `Dim_Date` | **16.359** | Toàn bộ các mốc ngày duy nhất trong 47 năm lịch sử |
| `Dim_Location` | **41.116** | Toàn bộ các cặp địa danh duy nhất (Quốc gia - Tỉnh/Bang - Thành phố) |
| `Dim_Target` | **139** | Danh mục phân loại mục tiêu du lịch, hàng không, dân sự |
| `Dim_Attack` | **9** | 9 hình thức tấn công độc nhất trong lịch sử GTD |
| `Dim_Weapon` | **45** | 45 tổ hợp phân loại vũ khí độc nhất |
| `Dim_Perpetrator` | **4.420** | Danh mục các tổ chức và cá nhân khủng bố |
| `Dim_Nationality` | **216** | Toàn bộ 216 quốc gia/vùng lãnh thổ quốc tịch nạn nhân |
| `Fact_Terrorism_Incident` | **181.691** | **Zero Data Loss (Khớp trọn vẹn 100% dữ liệu Staging)** |

> [!NOTE]
> Các bảng Dimension chỉ lưu **danh mục các thực thể độc nhất (Distinct Entities)** để tra cứu (Lookup), do đó số dòng ít hơn bảng Fact là đặc trưng thiết kế chuẩn của Data Warehouse, không phải bị thiếu dữ liệu.

### 5.2. Xử lý các sự cố thường gặp

| Hiện tượng sự cố | Nguyên nhân khả dĩ | Cách xử lý nhanh |
| :--- | :--- | :--- |
| **SSIS bị đơ/treo máy tại bước nạp Dimension** | SQL Server bị deadlock nội bộ giữa các luồng trao đổi dữ liệu song song (`CXSYNC_PORT`). | Chạy lệnh trong SSMS: `ALTER DATABASE SCOPED CONFIGURATION SET MAXDOP = 1;` trên database `GTD_Tourism_DW`. |
| **Fact nạp thiếu 749 dòng (180.942 dòng) dù SSIS báo xanh** | 749 dòng cuối nạp vào staging trễ hơn mốc biến `var_CET` 0.2 giây nên bị bộ lọc nguồn bỏ qua. | Task `INITIAL_LSET_CET` tính CET ở bước sau khi staging đã nạp xong (`GETDATE()` tại thời điểm đó) nên mọi dòng của lần chạy đều nằm trong cửa sổ `(LSET, CET]`. |
| **ETL dừng giữa chừng (mất điện, mất kết nối, task lỗi)** | `UPDATE_LSET` là bước cuối nên không chạy; package không bật Checkpoint/Transaction và Job đặt `@retry_attempts = 0`. Log ở trạng thái `FAILED` (task lỗi) hoặc kẹt ở `RUNNING` (tiến trình bị tắt). | LSET/CET giữ nguyên mốc của lần thành công gần nhất. Xem `FailedTaskName`/`ErrorMessage` trong `dbo.ETL_Execution_Log`, sửa nguyên nhân rồi chạy lại Job/Package từ đầu (an toàn vì staging bị TRUNCATE, Dim/Fact nạp theo upsert), sau đó đối soát bằng `04_test.sql`. |
| **Job báo lỗi không tìm thấy `Package.dtsx`** | Đường dẫn trong `@command` là tên ngắn 8.3 của máy nhóm. | Lấy tên ngắn bằng `dir /x`, sửa `@command` trong `03_create_job_gtd_etl.sql` rồi chạy lại script. |
| **Muốn xóa log và đặt lại LogID về 1 từ đầu** | Cột `LogID` là trường `IDENTITY`, lệnh `DELETE` không tự động reset bộ đếm. | Chạy lệnh trong SSMS: `TRUNCATE TABLE dbo.ETL_Execution_Log;`. |
| **Power BI (Trang ETL Monitoring) gom cụm các lần chạy vào 1 cột** | Power BI mặc định gom nhóm các lần chạy trong ngày theo `Date Hierarchy`. | Dùng cột `Run Batch = "Run " & ETL_Execution_Log[LogID]` (sort theo `LogID`) kéo vào trục X-axis. |
| **Phân hệ AI báo timeout khi kết nối SQL Server** | Địa chỉ `localhost` bị Windows phân giải sang IPv6 (`::1`) chậm trễ. | Trong tệp `source_code/ai_analytics/.env`, đặt `GTD_DB_SERVER=127.0.0.1` hoặc `.`. |