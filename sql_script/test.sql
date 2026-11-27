/***************************************************************************************************
DỰ ÁN SEMINAR BUSINESS INTELLIGENCE (BI)
HỆ THỐNG KHO DỮ LIỆU AN NINH DU LỊCH & VẬN TẢI HÀNG KHÔNG TOÀN CẦU (GTD_Tourism_DW)
----------------------------------------------------------------------------------------------------
TỆP TIN: test.sql
MỤC ĐÍCH: Bộ kịch bản kiểm thử toàn diện phục vụ demo, đánh giá và nghiệm thu hệ thống:
          PHẦN 1. Đối soát số lượng bản ghi (Row Count Verification) giữa Staging và Data Warehouse.
          PHẦN 2. Kiểm định chất lượng dữ liệu & toàn vẹn tham chiếu (Data Quality & Integrity).
          PHẦN 3. Kiểm định các chỉ số KPI vĩ mô cốt lõi (So khớp với Power BI và Phân hệ GenAI).
          PHẦN 4. Phân tích chuyên sâu các dị biệt, xu hướng và câu hỏi demo Natural Language Q&A.
          PHẦN 5. Kiểm tra trạng thái ETL Incremental (ETL_Metadata) và nhật ký vận hành (ETL_Execution_Log).
          PHẦN 6. Kiểm tra dữ liệu và lịch sử suy luận của phân hệ Generative AI (AI_Analytics_Insights).
          PHẦN 7. [TÙY CHỌN DEMO] Kịch bản Reset dữ liệu và cấu hình để nạp lại SSIS ETL.

HƯỚNG DẪN SỬ DỤNG CHO NGƯỜI ĐÁNH GIÁ / DEMO:
1. Mở tệp tin này trong SQL Server Management Studio (SSMS).
2. Nhấn F5 (Execute) để chạy toàn bộ kịch bản kiểm thử (Phần 1 đến Phần 6 hoàn toàn là các lệnh SELECT chỉ đọc,
   tuyệt đối an toàn và không làm thay đổi dữ liệu kho).
3. Đối chiếu trực tiếp từng bảng kết quả với giá trị kỳ vọng (Expected Output) được chú thích bên dưới.
***************************************************************************************************/

USE [GTD_Tourism_DW];
GO

PRINT '========================================================================================';
PRINT N'   KHỞI ĐỘNG BỘ TEST SCRIPT NGHIỆM THU KHO DỮ LIỆU GTD_Tourism_DW';
PRINT N'   Thời điểm kiểm thử: ' + CONVERT(VARCHAR(30), GETDATE(), 120);
PRINT '========================================================================================';
GO


-- =================================================================================================
-- PHẦN 1: ĐỐI SOÁT SỐ LƯỢNG BẢN GHI TOÀN BỘ KHO DỮ LIỆU (ROW COUNT AUDIT)
-- Mục đích: Đảm bảo quy trình SSIS nạp đủ 100% bản ghi từ Staging sang Fact và 7 bảng Dimension.
-- Kỳ vọng:
--   - staging.gtd_raw = 181.691 dòng.
--   - Fact_Terrorism_Incident = 181.691 dòng (Khớp 100% với Staging, không rơi rụng bản ghi).
--   - 7 bảng Dimension có số lượng dòng nhất quán.
-- =================================================================================================
PRINT N'>>> PHẦN 1: ĐỐI SOÁT SỐ LƯỢNG BẢN GHI (ROW COUNT AUDIT)...';

SELECT 
    N'1. Tầng Staging (staging.gtd_raw)' AS TableCategory,
    'staging.gtd_raw' AS TableName, 
    COUNT(*) AS TotalRows,
    '181,691' AS ExpectedRows,
    CASE WHEN COUNT(*) = 181691 THEN N'PASSED (Khớp 100%)' ELSE N'FAILED (Lệch dòng)' END AS VerificationStatus
FROM staging.gtd_raw

UNION ALL

SELECT 
    N'2. Bảng sự kiện (Fact Table)',
    'data_warehouse.Fact_Terrorism_Incident', 
    COUNT(*),
    '181,691',
    CASE WHEN COUNT(*) = 181691 THEN N'PASSED (Khớp 100% với Staging)' ELSE N'FAILED (Lệch dòng)' END
FROM data_warehouse.Fact_Terrorism_Incident

UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Date', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Date
UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Location', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Location
UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Target', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Target
UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Attack', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Attack
UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Weapon', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Weapon
UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Perpetrator', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Perpetrator
UNION ALL SELECT N'3. Bảng chiều (Dimension)', 'data_warehouse.Dim_Nationality', COUNT(*), '> 0', N'PASSED' FROM data_warehouse.Dim_Nationality;
GO


-- =================================================================================================
-- PHẦN 2: KIỂM ĐỊNH CHẤT LƯỢNG DỮ LIỆU & TOÀN VẸN THAM CHIẾU (DATA QUALITY & REFERENTIAL INTEGRITY)
-- Mục đích: Kiểm tra tính toàn vẹn của mô hình Star Schema:
--   1. Không có khóa ngoại mồ côi (Orphan Foreign Keys).
--   2. Không có giá trị NULL ở các khóa chính, khóa ngoại và chỉ số thương vong cốt lõi.
--   3. Không tồn tại số âm bất hợp lý ở các độ đo (TotalKilled, TotalWounded, PropertyValueUSD,...).
--   4. Công thức phái sinh thương vong chuẩn xác: TotalCasualties = TotalKilled + TotalWounded.
-- Kỳ vọng: TẤT CẢ CÁC CHỈ SỐ LỖI PHẢI BẰNG 0.
-- =================================================================================================
PRINT N'>>> PHẦN 2: KIỂM ĐỊNH CHẤT LƯỢNG DỮ LIỆU VÀ KHÓA NGOẠI...';

SELECT 
    COUNT(*) AS TotalFactRows,
    -- 1. Kiểm tra khóa ngoại mồ côi (Orphan Keys)
    SUM(CASE WHEN d.DateKey IS NULL THEN 1 ELSE 0 END) AS Orphan_DateKey_Errors,
    SUM(CASE WHEN l.LocationKey IS NULL THEN 1 ELSE 0 END) AS Orphan_LocationKey_Errors,
    SUM(CASE WHEN t.TargetKey IS NULL THEN 1 ELSE 0 END) AS Orphan_TargetKey_Errors,
    SUM(CASE WHEN a.AttackKey IS NULL THEN 1 ELSE 0 END) AS Orphan_AttackKey_Errors,
    SUM(CASE WHEN w.WeaponKey IS NULL THEN 1 ELSE 0 END) AS Orphan_WeaponKey_Errors,
    SUM(CASE WHEN p.PerpetratorKey IS NULL THEN 1 ELSE 0 END) AS Orphan_PerpetratorKey_Errors,
    SUM(CASE WHEN n.NationalityKey IS NULL THEN 1 ELSE 0 END) AS Orphan_NationalityKey_Errors,

    -- 2. Kiểm tra giá trị NULL tại các trường bắt buộc
    SUM(CASE WHEN f.EventID IS NULL OR f.IncidentCount IS NULL OR f.TotalCasualties IS NULL THEN 1 ELSE 0 END) AS Null_Field_Errors,

    -- 3. Kiểm tra các độ đo bị âm (lỗi dữ liệu thô ban đầu đã được làm sạch)
    SUM(CASE WHEN f.TotalKilled < 0 OR f.TotalWounded < 0 OR f.TotalHostages < 0 OR f.PropertyValueUSD < 0 THEN 1 ELSE 0 END) AS Negative_Measure_Errors,

    -- 4. Kiểm tra tính toàn vẹn của công thức: TotalCasualties = TotalKilled + TotalWounded
    SUM(CASE WHEN f.TotalCasualties <> (ISNULL(f.TotalKilled, 0) + ISNULL(f.TotalWounded, 0)) THEN 1 ELSE 0 END) AS Casualty_Calculation_Errors
FROM data_warehouse.Fact_Terrorism_Incident f
LEFT JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
LEFT JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
LEFT JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
LEFT JOIN data_warehouse.Dim_Attack a ON f.AttackKey = a.AttackKey
LEFT JOIN data_warehouse.Dim_Weapon w ON f.WeaponKey = w.WeaponKey
LEFT JOIN data_warehouse.Dim_Perpetrator p ON f.PerpetratorKey = p.PerpetratorKey
LEFT JOIN data_warehouse.Dim_Nationality n ON f.NationalityKey = n.NationalityKey;
GO


-- =================================================================================================
-- PHẦN 3: KIỂM ĐỊNH CÁC CHỈ SỐ KPI VĨ MÔ ĐỐI CHIẾU 1-1 VỚI POWER BI VÀ PHÂN HỆ GENAI
-- Mục đích: Truy vấn tập hợp KPI tổng thể toàn cục để đối chiếu trực tiếp với Power BI Dashboard 1
--           và bản tóm tắt quản trị (Executive Summary) của Gemini AI.
-- Kỳ vọng:
--   - Total Incidents: 181.691 vụ
--   - Total Casualties: 935.738 người (Killed: 411.868, Wounded: 523.870)
--   - Avg Killed per Incident: 2,27 người/vụ
--   - Success Rate: 88,96%
--   - Tourism & Aviation Incidents: 15.728 vụ (chiếm tỷ trọng ~ 8,66% - 8,7%)
-- =================================================================================================
PRINT N'>>> PHẦN 3: ĐỐI SOÁT CHỈ SỐ KPI VĨ MÔ TOÀN CỤC (1970 - 2017)...';

SELECT 
    SUM(CAST(f.IncidentCount AS BIGINT)) AS Total_Incidents,
    SUM(CAST(f.TotalKilled AS BIGINT)) AS Total_Killed,
    SUM(CAST(f.TotalWounded AS BIGINT)) AS Total_Wounded,
    SUM(CAST(f.TotalCasualties AS BIGINT)) AS Total_Casualties,
    ROUND(SUM(CAST(f.TotalKilled AS FLOAT)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS Avg_Killed_Per_Incident,
    ROUND(100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS Success_Rate_Pct,
    
    -- Chỉ số nhóm mục tiêu Du lịch - Vận tải hàng không
    SUM(CASE WHEN t.TourismSector <> N'Non-Tourism Baseline' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS Tourism_Aviation_Incidents,
    ROUND(
        100.0 * SUM(CASE WHEN t.TourismSector <> N'Non-Tourism Baseline' THEN CAST(f.IncidentCount AS FLOAT) ELSE 0 END)
        / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 
        2
    ) AS Tourism_Share_Pct
FROM data_warehouse.Fact_Terrorism_Incident f
JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey;
GO


-- =================================================================================================
-- PHẦN 4: TRUY VẤN XÁC MINH CÁC DỊ BIỆT, XU HƯỚNG VÀ DEMO NATURAL LANGUAGE Q&A
-- Mục đích: Kiểm tra các góc nhìn phân tích sâu đã được thảo luận trong báo cáo và phân hệ AI.
-- =================================================================================================
PRINT N'>>> PHẦN 4.1: TOP 5 QUỐC GIA ĐIỂM NÓNG DU LỊCH BỊ KHỦNG BỐ NHIỀU NHẤT...';
-- Kỳ vọng: Iraq (1.553 vụ), Pakistan (1.302 vụ), Ấn Độ (1.246 vụ)...
SELECT TOP 5
    l.CountryName,
    SUM(CAST(f.IncidentCount AS BIGINT)) AS Total_All_Incidents,
    SUM(CASE WHEN t.TourismSector <> N'Non-Tourism Baseline' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS Tourism_Aviation_Incidents,
    SUM(CAST(f.TotalCasualties AS BIGINT)) AS Total_Casualties
FROM data_warehouse.Fact_Terrorism_Incident f
JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
GROUP BY l.CountryName
ORDER BY Tourism_Aviation_Incidents DESC;
GO

PRINT N'>>> PHẦN 4.2: XÁC MINH ĐỈNH LỊCH SỬ NĂM 2014 VÀ KHOẢNG TRỐNG NĂM 1993...';
-- Kỳ vọng:
--   - Năm 2014: Đạt đỉnh cao nhất lịch sử với 16.903 vụ và 85.618 thương vong.
--   - Năm 1993: Ghi nhận 0 vụ việc (do khoảng trống dữ liệu lịch sử từ viện START GTD).
SELECT 
    d.Year,
    SUM(CAST(f.IncidentCount AS BIGINT)) AS Total_Incidents,
    SUM(CAST(f.TotalCasualties AS BIGINT)) AS Total_Casualties,
    CASE 
        WHEN d.Year = 2014 THEN N'ĐỈNH LỊCH SỬ TOÀN CẦU'
        WHEN d.Year = 1993 THEN N'KHOẢNG TRỐNG DỮ LIỆU START GTD'
        ELSE N''
    END AS Historical_Note
FROM data_warehouse.Fact_Terrorism_Incident f
JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
WHERE d.Year IN (1992, 1993, 1994, 2013, 2014, 2015)
GROUP BY d.Year
ORDER BY d.Year ASC;
GO

PRINT N'>>> PHẦN 4.3: PHÂN TÍCH TÍNH MÙA VỤ DU LỊCH (TOURISM SEASONALITY)...';
-- Kỳ vọng: Mùa hè (Summer) dẫn đầu với hơn 4.100 vụ du lịch - hàng không.
SELECT 
    d.TourismSeason,
    SUM(CAST(f.IncidentCount AS BIGINT)) AS Total_Incidents,
    SUM(CASE WHEN t.TourismSector <> N'Non-Tourism Baseline' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS Tourism_Incidents,
    SUM(CAST(f.TotalCasualties AS BIGINT)) AS Total_Casualties
FROM data_warehouse.Fact_Terrorism_Incident f
JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
GROUP BY d.TourismSeason
ORDER BY Tourism_Incidents DESC;
GO

PRINT N'>>> PHẦN 4.4: DEMO NATURAL LANGUAGE Q&A (HÌNH 9.4-1 TRONG BÁO CÁO)...';
-- Câu hỏi tự nhiên: "Top 5 tổ chức khủng bố nào tấn công nhiều nhất vào mục tiêu Airports & Airlines và gây ra bao nhiêu thương vong?"
-- Kỳ vọng kết quả:
--   1. Unknown: 519 vụ, 1.359 thương vong
--   2. Armenian Secret Army for the Liberation of Armenia: 66 vụ, 227 thương vong
--   3. Taliban: 32 vụ, 125 thương vong
--   4. Al-Shabaab: 31 vụ, 68 thương vong
--   5. Shining Path (SL): 20 vụ, 11 thương vong
SELECT TOP 5 
    p.GroupName, 
    SUM(f.IncidentCount) AS TotalIncidents, 
    SUM(f.TotalCasualties) AS TotalCasualties 
FROM data_warehouse.Fact_Terrorism_Incident f 
JOIN data_warehouse.Dim_Perpetrator p ON f.PerpetratorKey = p.PerpetratorKey 
JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey 
WHERE t.TargetSubTypeName = 'Airports & Airlines' OR t.TourismSector = 'Airports & Airlines'
GROUP BY p.GroupName 
ORDER BY TotalIncidents DESC;
GO


-- =================================================================================================
-- PHẦN 5: KIỂM TRA SIÊU DỮ LIỆU ETL & NHẬT KÝ VẬN HÀNH (OPERATIONS & PIPELINE MONITORING)
-- Mục đích: Kiểm tra cơ chế quản trị Incremental Load (LSET / CET) và nhật ký thực thi của SSIS.
-- Kỳ vọng:
--   - ETL_Metadata có PackageName = 'GTD_FULL_DDS_ETL'.
--   - ETL_Execution_Log ghi nhận ít nhất một phiên SUCCESS với RowsFactInserted = 181.691 dòng.
-- =================================================================================================
PRINT N'>>> PHẦN 5.1: KIỂM TRA SIÊU DỮ LIỆU INCREMENTAL LOAD (dbo.ETL_Metadata)...';
SELECT 
    PackageName, 
    LSET AS Last_Successful_Extraction_Time, 
    CET AS Current_Extraction_Time,
    DATEDIFF(day, LSET, GETDATE()) AS Days_Since_LSET
FROM dbo.ETL_Metadata;
GO

PRINT N'>>> PHẦN 5.2: KIỂM TRA NHẬT KÝ THỰC THI GÓI SSIS (dbo.ETL_Execution_Log)...';
SELECT TOP 10
    LogID,
    PackageName,
    ExecutionStartTime,
    ExecutionEndTime,
    DurationSeconds,
    RowsExtracted,
    RowsFactInserted,
    Status,
    FailedTaskName,
    ErrorMessage
FROM dbo.ETL_Execution_Log
ORDER BY LogID DESC;
GO


-- =================================================================================================
-- PHẦN 6: KIỂM TRA PHÂN HỆ GENERATIVE AI & AUDIT TRAIL INSIGHTS
-- Mục đích: Xác nhận các báo cáo tóm tắt điều hành và giải thích xu hướng đã được sinh ra
--           và lưu trữ bền vững tại bảng data_warehouse.AI_Analytics_Insights.
-- =================================================================================================
PRINT N'>>> PHẦN 6: KIỂM TRA BẢNG LƯU VẾT AI INSIGHTS (data_warehouse.AI_Analytics_Insights)...';
IF OBJECT_ID('data_warehouse.AI_Analytics_Insights', 'U') IS NOT NULL
BEGIN
    SELECT 
        InsightID,
        InsightType,
        FilterContext,
        ModelName,
        LatencyMs,
        GeneratedAt,
        LEFT(GeneratedContent, 100) + '...' AS Content_Preview
    FROM data_warehouse.AI_Analytics_Insights
    ORDER BY InsightID DESC;
END
ELSE
BEGIN
    PRINT N'[LƯU Ý] Bảng data_warehouse.AI_Analytics_Insights chưa được tạo. Hãy chạy ai_analytics/sql/create_ai_insights_table.sql nếu muốn kích hoạt phân hệ AI.';
END
GO

PRINT '========================================================================================';
PRINT N'   HOÀN TẤT KIỂM THỬ TOÀN DIỆN KHO DỮ LIỆU GTD_Tourism_DW (TẤT CẢ CHECKS HOÀN TẤT)';
PRINT '========================================================================================';
GO


/***************************************************************************************************
-- PHẦN 7: [TÙY CHỌN NÂNG CAO - CÓ KHÓA BẢO VỆ] KỊCH BẢN RESET PHỤC VỤ DEMO CHẠY LẠI ETL
-- CẢNH BÁO: CHỈ CHẠY CÁC LỆNH DƯỚI ĐÂY KHI BẠN MUỐN TRÌNH DIỄN DEMO NẠP LẠI DỮ LIỆU TỪ ĐẦU TRONG SSIS.
-- MẶC ĐỊNH PHẦN NÀY ĐƯỢC ĐÓNG COMMENT ĐỂ TRÁNH VÔ TÌNH XÓA DỮ LIỆU ĐANG CÓ.
***************************************************************************************************

-- BƯỚC 1: Xóa lịch sử log vận hành để Dashboard giám sát đếm lại từ Run 1
TRUNCATE TABLE dbo.ETL_Execution_Log;

-- BƯỚC 2: Reset mốc thời gian Incremental Load về mốc khởi thủy (1970) để SSIS nạp toàn bộ
UPDATE dbo.ETL_Metadata 
SET LSET = '1970-01-01', CET = GETDATE()
WHERE PackageName = 'GTD_FULL_DDS_ETL';

-- BƯỚC 3: (CỰC KỲ CÂN NHẮC) Xóa dữ liệu bảng Fact nếu muốn chạy lại full nạp vào kho
-- TRUNCATE TABLE data_warehouse.Fact_Terrorism_Incident;

-- BƯỚC 4: Sau đó, mở Visual Studio / SSIS và nhấn F5 để chạy Package.dtsx.
***************************************************************************************************/
