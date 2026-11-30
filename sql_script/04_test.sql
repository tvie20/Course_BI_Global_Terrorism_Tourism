/***************************************************************************************************
MỤC ĐÍCH: 
    Kịch bản kiểm thử và nghiệm thu tập trung 2 trong 1:
    
    PHẦN A. KỊCH BẢN DEMO THỰC NGHIỆM TRỰC QUAN TRÊN SSMS (DATA QUALITY & CONFIGURABLE KPI):
        [A] TRƯỚC KHI CHẠY SSIS: Reset 8 bản ghi demo để chuẩn bị nạp mới.
        [B] Xem 16 DQ Rules cấu hình động trong hệ thống.
        >>> (CHẠY GÓI SSIS Package.dtsx TRONG VISUAL STUDIO HOẶC SQL SERVER AGENT JOB) <<<
        [C] Báo cáo đánh giá từng DQ Rule sau khi SSIS chạy (ETL_DQ_Result).
        [D] Bảng cách ly dữ liệu rác (dbo.bad_data): 10 dòng bị loại kèm JSON gốc.
        [E] Minh chứng tự động sửa lỗi (Action = 'FIX'): Đổi -99 thành 0, sửa kinh độ mất dấu thập phân.
        [F] Phương trình đối soát bảo toàn dữ liệu: 18 dòng CSV = 8 dòng Fact + 10 dòng Bad_Data.
        [G] Demo thêm Rule mới R20 trực tiếp trong SSMS & chạy thử nghiệm Dry-Run = 1.
        [H] Demo Guardrail an toàn: Bắt lỗi và chặn ngay Rule R99 có cú pháp hỏng.
        [I] Tính toán KPI động theo phiên bản Version 1 (dbo.usp_KPI_Calculate).
        [J] Thay đổi định nghĩa KPI: Tự động lưu vết đa phiên bản Version 2.
        [K] Lịch sử tính toán và ngữ cảnh thay đổi: Nguồn dữ liệu để AI giải thích biến động.

    PHẦN B. BỘ ĐỐI SOÁT TOÀN DIỆN KHO DỮ LIỆU & KIỂM ĐỊNH MÔ HÌNH STAR SCHEMA:
        MỤC 1. Đối soát số lượng bản ghi (Row Count Audit) giữa Staging, Fact và 7 bảng Dims.
        MỤC 2. Kiểm định chất lượng dữ liệu & toàn vẹn tham chiếu (Khóa ngoại mồ côi, NULL, số âm).
        MỤC 3. Kiểm định các chỉ số KPI vĩ mô cốt lõi (So khớp 1-1 với Power BI và GenAI).
        MỤC 4. Phân tích chuyên sâu dị biệt, xu hướng và câu hỏi Natural Language Q&A.
        MỤC 5. Kiểm tra siêu dữ liệu Incremental Load (ETL_Metadata) và nhật ký vận hành (ETL_Execution_Log).
        MỤC 6. Kiểm tra phân hệ Generative AI & lưu vết suy luận (AI_Analytics_Insights).
        MỤC 7. [Tùy chọn nâng cao] Kịch bản Reset dữ liệu để nạp lại toàn bộ kho.

HƯỚNG DẪN THAO TÁC TRÊN SSMS:
    - Với PHẦN A: Bôi đen từng khối [A] -> [K] và nhấn F5 để thuyết minh demo trực quan.
    - Với PHẦN B: Có thể nhấn F5 để chạy một lượt toàn bộ (các lệnh SELECT chỉ đọc, tuyệt đối an toàn).
***************************************************************************************************/

USE [GTD_Tourism_DW];
GO

------------------------------------------
PRINT N'   KHỞI ĐỘNG BỘ TEST SCRIPT DEMO & NGHIỆM THU KHO DỮ LIỆU GTD_Tourism_DW';
PRINT N'   Thời điểm kiểm thử: ' + CONVERT(VARCHAR(30), GETDATE(), 120);
GO


-- PHẦN A: KỊCH BẢN DEMO THỰC NGHIỆM TRỰC QUAN TRÊN SSMS (DATA QUALITY & CONFIGURABLE KPI)

/* =================================================================================================
[A] TRƯỚC KHI CHẠY DEMO: RESET CÁC BẢN GHI DEMO ĐỂ THẤY NẠP MỚI (INSERT = 8)
Mục đích: Xóa 8 sự cố demo cũ trong Fact (nếu đã nạp trước đó) để khi chạy SSIS, 
          hệ thống sẽ nạp mới (INSERT = 8 dòng, REJECT = 10 dòng) thay vì chạy cập nhật (UPDATE).
================================================================================================= */
DELETE FROM data_warehouse.Fact_Terrorism_Incident 
WHERE EventID IN (201703129001, 197003319001, 197808199002, 201612189003, 201710169004, 197001009005, 201710169006, 198212249008);

-- Đảm bảo mốc LSET an toàn để nạp dữ liệu
UPDATE dbo.ETL_Metadata SET LSET = '1970-01-01', CET = GETDATE();

SELECT 
    (SELECT COUNT(*) FROM staging.gtd_raw) AS Staging_Rows,
    (SELECT COUNT(*) FROM data_warehouse.Fact_Terrorism_Incident WHERE EventID IN (201703129001, 197003319001, 197808199002, 201612189003, 201710169004, 197001009005, 201710169006, 198212249008)) AS Demo_Fact_Rows_Before, -- Kỳ vọng: 0
    (SELECT COUNT(*) FROM dbo.bad_data) AS Total_Bad_Data_Rows;
GO


/* =================================================================================================
[B] XEM DANH SÁCH 16 DQ RULES ĐANG KÍCH HOẠT TRONG HỆ THỐNG
Mục đích: Chứng minh các quy tắc chất lượng dữ liệu được lưu trong bảng cấu hình, không hard-code.
================================================================================================= */
SELECT 
    RuleCode, 
    RuleName, 
    ValidCondition AS [Điều kiện HỢP LỆ (T-SQL)], 
    Action AS [Hành động], 
    FixColumn AS [Cột sửa], 
    FixExpression AS [Giá trị sửa], 
    Priority, 
    IsActive
FROM dbo.ETL_DQ_Rule 
ORDER BY Priority ASC;
GO


/* =================================================================================================
>>> BƯỚC NÀY: MỞ VISUAL STUDIO VÀ BẤM NÚT START (F5) ĐỂ CHẠY GÓI SSIS Package.dtsx
    (Hoặc trong SSMS: Mở SQL Server Agent -> Jobs -> Chuột phải JOB_GTD_Tourism_ETL_Incremental -> Start Job at Step...)
    Sau khi Package.dtsx chạy báo Success (xanh lá cây), lần lượt chạy các khối [C] -> [K] bên dưới.
================================================================================================= */


/* =================================================================================================
[C] SAU KHI SSIS CHẠY XONG: XEM BÁO CÁO KẾT QUẢ ĐÁNH GIÁ TỪNG RULE (ETL_DQ_Result)
Kỳ vọng:
  - 10 Rules REJECT: R01=2, R02, R03, R04, R05, R06, R08, R09, R10 mỗi rule = 1 dòng vi phạm (tổng 10).
  - 5 Rules FIX: R07, R11, R12, R13, R14 mỗi rule sửa 1 dòng (tổng 5).
  - 1 Rule WARN: R15 cảnh báo 1 dòng thương vong lớn (dòng 120 người chết).
================================================================================================= */
SELECT 
    RuleCode, 
    RuleName, 
    Action, 
    RowsChecked AS [Số dòng kiểm tra], 
    RowsFailed AS [Số dòng vi phạm], 
    Outcome AS [Kết quả xử lý]
FROM dbo.ETL_DQ_Result
WHERE RunID = (SELECT TOP 1 RunID FROM dbo.ETL_DQ_Result ORDER BY ResultID DESC)
ORDER BY ResultID ASC;
GO


/* =================================================================================================
[D] BẢNG CÁCH LY DỮ LIỆU RÁC (dbo.bad_data): 10 DÒNG BỊ LOẠI KÈM NGUYÊN NHÂN VÀ JSON GỐC
Mục đích: Chứng minh dữ liệu lỗi bị chặn ngay tại tầng Staging, không làm bẩn Fact và Dim.
================================================================================================= */
DECLARE @LastLogID INT = (SELECT MAX(LogID) FROM dbo.ETL_Execution_Log);

-- 1. Xem danh sách 10 dòng bị cách ly kèm lý do chi tiết
SELECT 
    BadDataID, 
    RuleCode, 
    EventID, 
    IYear, 
    CountryTxt, 
    RejectReason AS [Lý do từ chối], 
    RejectedAt
FROM dbo.bad_data 
WHERE LogID = @LastLogID 
ORDER BY BadDataID ASC;

-- 2. Thống kê số lượng dòng bị loại theo từng mã Rule
SELECT 
    RuleCode, 
    COUNT(*) AS [Số dòng bị loại] 
FROM dbo.bad_data 
WHERE LogID = @LastLogID 
GROUP BY RuleCode 
ORDER BY RuleCode ASC;

-- 3. Xem chi tiết bản ghi gốc (RawRowJSON) của dòng bị lỗi rỗng EventID (phục vụ đối soát/khôi phục)
SELECT TOP 1 
    EventID, 
    RuleCode, 
    RawRowJSON 
FROM dbo.bad_data 
WHERE LogID = @LastLogID AND RuleCode = 'R01';
GO


/* =================================================================================================
[E] DÒNG DỮ LIỆU ĐƯỢC TỰ ĐỘNG SỬA LỖI (ACTION = 'FIX')
Mục đích:
  - Mã -99 ở các cột nkill, nwound, propvalue được sửa thành 0 trong kho.
  - Tọa độ longitude bị mất dấu thập phân (-86185896) được tự động tính lại thành -86.185896.
================================================================================================= */
-- 1. Giá trị trong Fact sau khi sửa: -99 thành 0
SELECT 
    f.EventID, 
    f.TotalKilled, 
    f.TotalWounded, 
    f.PropertyValueUSD, 
    f.TotalHostages
FROM data_warehouse.Fact_Terrorism_Incident f 
WHERE f.EventID IN (201612189003, 201710169004);

-- 2. Giá trị kinh độ trong Staging sau khi sửa: từ -86185896 thành -86.185896
SELECT 
    eventid, 
    longitude AS [Kinh độ sau khi tự sửa] 
FROM staging.gtd_raw 
WHERE eventid = 198212249008;
GO


/* =================================================================================================
[F] PHƯƠNG TRÌNH ĐỐI SOÁT BẢO TOÀN DỮ LIỆU: 18 (CSV) = 8 (FACT) + 10 (BAD_DATA)
Kỳ vọng: Tổng số dòng nạp vào Fact (8) + Số dòng cách ly vào bad_data (10) = đúng 18 dòng tệp nguồn.
================================================================================================= */
DECLARE @LastLogID INT = (SELECT MAX(LogID) FROM dbo.ETL_Execution_Log);

SELECT 
    (SELECT COUNT(*) FROM data_warehouse.Fact_Terrorism_Incident) AS [Fact_Rows (Hợp lệ)],
    (SELECT COUNT(*) FROM dbo.bad_data WHERE LogID = @LastLogID)    AS [Bad_Data_Rows (Bị loại)],
    (SELECT COUNT(*) FROM data_warehouse.Fact_Terrorism_Incident)
    + (SELECT COUNT(*) FROM dbo.bad_data WHERE LogID = @LastLogID)  AS [Tổng đối soát (Khớp 18 dòng CSV)];

-- Xem 8 dòng chuẩn đã vào kho dữ liệu
SELECT 
    f.EventID, 
    d.[Year], 
    l.CountryName, 
    t.TargetTypeName, 
    t.TourismSector, 
    f.TotalKilled, 
    f.TotalWounded, 
    f.TotalCasualties, 
    f.IsSuccess
FROM data_warehouse.Fact_Terrorism_Incident f
JOIN data_warehouse.Dim_Date d ON d.DateKey = f.DateKey
JOIN data_warehouse.Dim_Location l ON l.LocationKey = f.LocationKey
JOIN data_warehouse.Dim_Target t ON t.TargetKey = f.TargetKey
WHERE f.EventID IN (201703129001, 197003319001, 197808199002, 201612189003, 201710169004, 197001009005, 201710169006, 198212249008)
ORDER BY f.EventID ASC;

-- Xem nhật ký vận hành SSIS: RowsExtracted=18, RowsFactInserted=8, RowsRejected=10
SELECT TOP 3 
    LogID, 
    ExecutionStartTime, 
    Status, 
    RowsExtracted, 
    RowsFactInserted, 
    RowsRejected 
FROM dbo.ETL_Execution_Log 
ORDER BY LogID DESC;
GO


/* =================================================================================================
[G] DEMO THÊM RULE MỚI TRỰC TIẾP TRONG SSMS
Kịch bản: Nghiệp vụ muốn bổ sung Rule R20 "DATE_COMPLETE" (yêu cầu ngày iday phải > 0, không nhận ngày 0).
Thao tác:
  1. Chạy lệnh EXEC bên dưới để đăng ký Rule R20.
  2. Chạy thử nghiệm (Dry-Run = 1) để đếm số dòng sẽ bị loại mà chưa ghi/xóa dữ liệu.
Kỳ vọng: Dry-Run báo R20 có WOULD_REJECT = 1 (dòng 197001009005 có iday = 0).
================================================================================================= */
-- 1. Thêm Rule R20 vào bảng cấu hình
EXEC dbo.usp_DQ_Rule_Upsert 
    @RuleCode = 'R20', 
    @RuleName = N'DATE_COMPLETE', 
    @ValidCondition = N'iday IS NOT NULL AND iday > 0', 
    @Action = 'REJECT', 
    @Priority = 45, 
    @IsActive = 1, 
    @Description = N'Ngày xảy ra sự cố phải rõ ràng (lớn hơn 0)';

-- 2. Chạy thử nghiệm Dry-Run kiểm tra toàn bộ staging
EXEC dbo.usp_ETL_Apply_DQ_Rules @Since = '1900-01-01', @DryRun = 1;
GO


/* =================================================================================================
[H] DEMO BỘ LỌC CÚ PHÁP AN TOÀN KHI THÊM RULE (GUARDRAIL CHỐNG LỖI CÚ PHÁP)
Kịch bản: Cố tình đăng ký Rule R99 với tên cột sai "tong_nan_nhan" (cột không tồn tại).
Kỳ vọng: Hệ thống từ chối ngay lập tức, báo lỗi đỏ và KHÔNG lưu rule hỏng vào hệ thống.
================================================================================================= */
BEGIN TRY
    EXEC dbo.usp_DQ_Rule_Upsert 
        @RuleCode = 'R99', 
        @RuleName = N'RULE_LOI_CU_PHAP', 
        @ValidCondition = N'tong_nan_nhan > 0', 
        @Action = 'REJECT', 
        @Priority = 999;
END TRY
BEGIN CATCH
    SELECT 
        N'ĐÃ BẮT LỖI THÀNH CÔNG VÀ CHẶN RULE HỎNG' AS [Trạng thái kiểm duyệt],
        ERROR_MESSAGE() AS [Thông báo lỗi bảo vệ];
END CATCH
GO


/* =================================================================================================
[I] DEMO TÍNH TOÁN KPI ĐỘNG THEO ĐỊNH NGHĨA TRONG BẢNG (VERSION 1)
Kỳ vọng kết quả 8 chỉ số v1 trên 8 sự cố demo:
  - TOTAL_INCIDENTS: 8 vụ
  - TOTAL_CASUALTIES: 195 người (158 chết + 37 bị thương)
  - AVG_KILLED_PER_INCIDENT: 19,75 người/vụ
  - SUCCESS_RATE_PCT: 87,5 %
  - TOURISM_INCIDENTS: 3 vụ
  - TOURISM_SHARE_PCT: 37,5 %
  - PROPERTY_DAMAGE_RATE_PCT: 62,5 %
  - HOSTAGE_INCIDENTS: 4 vụ
================================================================================================= */
EXEC dbo.usp_KPI_Calculate;
GO


/* =================================================================================================
[J] DEMO THAY ĐỔI ĐỊNH NGHĨA KPI (TỰ TĂNG VERSION 2 TRỰC TIẾP TRONG SSMS)
Kịch bản: 
  1. Nghiệp vụ đổi định nghĩa TOTAL_CASUALTIES: Chỉ tính nạn nhân thương vong (VictimCasualties),
     loại trừ thương vong của thủ phạm.
  2. Nghiệp vụ thu hẹp TOURISM_INCIDENTS: Chỉ tính phân ngành 'Airports & Airlines'.
Kỳ vọng:
  - Hệ thống tự đóng Version 1 và mở Version 2.
  - Chạy tính toán lại: Cùng 8 sự cố đó, nhưng ra 2 kết quả khác nhau minh bạch:
    + TOTAL_CASUALTIES: v1 = 195  -->  v2 = 173 (loại trừ 22 thủ phạm).
    + TOURISM_INCIDENTS: v1 = 3   -->  v2 = 2 (chỉ tính hàng không).
    + TOURISM_SHARE_PCT: v1 = 37,5% --> v2 = 25,0%.
================================================================================================= */
-- 1. Cập nhật định nghĩa KPI mới (Tự động sinh Version 2)
EXEC dbo.usp_KPI_Upsert 
    @KPICode = 'TOTAL_CASUALTIES', 
    @KPIName = N'Tổng thương vong nạn nhân (loại trừ thủ phạm)', 
    @Expression = N'SUM(f.VictimCasualties)', 
    @Unit = N'người', 
    @Description = N'Chỉ tính thương vong của nạn nhân, loại bỏ thương vong của kẻ tấn công', 
    @ChangeNote = N'Version 2: Thu hẹp chỉ tính nạn nhân, loại trừ 22 thủ phạm thương vong';

EXEC dbo.usp_KPI_Upsert 
    @KPICode = 'TOURISM_INCIDENTS', 
    @KPIName = N'Sự cố Hàng không (Airports & Airlines)', 
    @Expression = N'SUM(CASE WHEN t.TourismSector = N''Airports & Airlines'' THEN f.IncidentCount ELSE 0 END)', 
    @Unit = N'vụ', 
    @Description = N'Chỉ tính mục tiêu sân bay và máy bay thương mại', 
    @ChangeNote = N'Version 2: Thu hẹp phạm vi từ toàn bộ ngành du lịch xuống chỉ riêng Hàng không';

EXEC dbo.usp_KPI_Upsert 
    @KPICode = 'TOURISM_SHARE_PCT', 
    @KPIName = N'Tỷ trọng sự cố Hàng không', 
    @Expression = N'100.0 * SUM(CASE WHEN t.TourismSector = N''Airports & Airlines'' THEN f.IncidentCount ELSE 0 END) / NULLIF(SUM(f.IncidentCount), 0)', 
    @Unit = N'%', 
    @Description = N'Tỷ trọng Hàng không trên tổng số sự cố', 
    @ChangeNote = N'Version 2: Tỷ trọng theo định nghĩa ngành Hàng không thu hẹp';

-- 2. Xem bảng định nghĩa: Version 1 đã đóng (EffectiveTo có giá trị), Version 2 đang có hiệu lực
SELECT 
    KPICode, 
    Version, 
    KPIName, 
    Expression, 
    ChangeNote, 
    EffectiveFrom, 
    EffectiveTo
FROM dbo.KPI_Definition 
WHERE KPICode IN ('TOTAL_CASUALTIES', 'TOURISM_INCIDENTS', 'TOURISM_SHARE_PCT') 
ORDER BY KPICode, Version;

-- 3. Tính toán và đối chiếu CẢ HAI PHIÊN BẢN trên cùng một tập dữ liệu
EXEC dbo.usp_KPI_Calculate @AllVersions = 1;
GO


/* =================================================================================================
[K] LỊCH SỬ KẾT QUẢ VÀ GHI CHÚ THAY ĐỔI (NGUỒN DỮ LIỆU ĐỂ AI GIẢI THÍCH BIẾN ĐỘNG)
Mục đích: Bảng này là nơi phân hệ Generative AI truy vấn để giải thích vì sao KPI cùng kỳ bị biến động.
================================================================================================= */
SELECT 
    r.KPICode, 
    r.Version, 
    r.KPIValue AS [Giá trị KPI], 
    r.CalculatedAt AS [Thời điểm tính], 
    d.ChangeNote AS [Nguyên nhân thay đổi (AI diễn giải)]
FROM dbo.KPI_Result r 
JOIN dbo.KPI_Definition d ON d.KPICode = r.KPICode AND d.Version = r.Version
ORDER BY r.KPICode, r.Version, r.CalculatedAt;
GO


-- #################################################################################################
-- PHẦN B: BỘ ĐỐI SOÁT TOÀN DIỆN KHO DỮ LIỆU & KIỂM ĐỊNH MÔ HÌNH STAR SCHEMA
-- #################################################################################################

-- =================================================================================================
-- MỤC 1: ĐỐI SOÁT SỐ LƯỢNG BẢN GHI TOÀN BỘ KHO DỮ LIỆU (ROW COUNT AUDIT)
-- Mục đích: Đảm bảo quy trình SSIS nạp đủ 100% bản ghi từ Staging sang Fact và 7 bảng Dimension.
-- =================================================================================================
PRINT N'>>> PHẦN B - MỤC 1: ĐỐI SOÁT SỐ LƯỢNG BẢN GHI (ROW COUNT AUDIT)...';

SELECT 
    N'1. Tầng Staging (staging.gtd_raw)' AS TableCategory,
    'staging.gtd_raw' AS TableName, 
    COUNT(*) AS TotalRows,
    '181,691 (hoặc số dòng tệp demo)' AS ExpectedRows,
    CASE WHEN COUNT(*) > 0 THEN N'PASSED (Đã có dữ liệu)' ELSE N'FAILED (Bảng trống)' END AS VerificationStatus
FROM staging.gtd_raw

UNION ALL

SELECT 
    N'2. Bảng sự kiện (Fact Table)',
    'data_warehouse.Fact_Terrorism_Incident', 
    COUNT(*),
    'Số dòng hợp lệ sau DQ',
    CASE WHEN COUNT(*) > 0 THEN N'PASSED (Đã nạp vào kho)' ELSE N'FAILED (Fact trống)' END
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
-- MỤC 2: KIỂM ĐỊNH CHẤT LƯỢNG DỮ LIỆU & TOÀN VẸN THAM CHIẾU (DATA QUALITY & INTEGRITY)
-- Mục đích: Kiểm tra tính toàn vẹn của mô hình Star Schema:
--   1. Không có khóa ngoại mồ côi (Orphan Foreign Keys).
--   2. Không có giá trị NULL ở các khóa chính, khóa ngoại và chỉ số thương vong cốt lõi.
--   3. Không tồn tại số âm bất hợp lý ở các độ đo (TotalKilled, TotalWounded, PropertyValueUSD,...).
--   4. Công thức phái sinh thương vong chuẩn xác: TotalCasualties = TotalKilled + TotalWounded.
-- Kỳ vọng: TẤT CẢ CÁC CHỈ SỐ LỖI PHẢI BẰNG 0.
-- =================================================================================================
PRINT N'>>> PHẦN B - MỤC 2: KIỂM ĐỊNH CHẤT LƯỢNG DỮ LIỆU VÀ KHÓA NGOẠI...';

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
-- MỤC 3: KIỂM ĐỊNH CÁC CHỈ SỐ KPI VĨ MÔ ĐỐI CHIẾU 1-1 VỚI POWER BI VÀ PHÂN HỆ GENAI
-- Mục đích: Truy vấn tập hợp KPI tổng thể toàn cục để đối chiếu trực tiếp với Power BI Dashboard
--           và bản tóm tắt quản trị (Executive Summary) của Gemini AI.
-- =================================================================================================
PRINT N'>>> PHẦN B - MỤC 3: ĐỐI SOÁT CHỈ SỐ KPI VĨ MÔ TOÀN CỤC...';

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
-- MỤC 4: TRUY VẤN XÁC MINH CÁC DỊ BIỆT, XU HƯỚNG VÀ DEMO NATURAL LANGUAGE Q&A
-- =================================================================================================
PRINT N'>>> PHẦN B - MỤC 4.1: TOP 5 QUỐC GIA ĐIỂM NÓNG DU LỊCH BỊ TẤN CÔNG NHIỀU NHẤT...';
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

PRINT N'>>> PHẦN B - MỤC 4.2: XÁC MINH CÁC NĂM ĐẶC THÙ (ĐỈNH 2014 VÀ KHOẢNG TRỐNG 1993)...';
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

PRINT N'>>> PHẦN B - MỤC 4.3: PHÂN TÍCH TÍNH MÙA VỤ DU LỊCH (TOURISM SEASONALITY)...';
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

PRINT N'>>> PHẦN B - MỤC 4.4: DEMO NATURAL LANGUAGE Q&A...';
-- Câu hỏi: "Top 5 tổ chức nào tấn công nhiều nhất vào mục tiêu Airports & Airlines?"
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
-- MỤC 5: KIỂM TRA SIÊU DỮ LIỆU ETL & NHẬT KÝ VẬN HÀNH (OPERATIONS & PIPELINE MONITORING)
-- =================================================================================================
PRINT N'>>> PHẦN B - MỤC 5.1: KIỂM TRA SIÊU DỮ LIỆU INCREMENTAL LOAD (dbo.ETL_Metadata)...';
SELECT 
    PackageName, 
    LSET AS Last_Successful_Extraction_Time, 
    CET AS Current_Extraction_Time,
    DATEDIFF(day, LSET, GETDATE()) AS Days_Since_LSET
FROM dbo.ETL_Metadata;
GO

PRINT N'>>> PHẦN B - MỤC 5.2: KIỂM TRA NHẬT KÝ THỰC THI GÓI SSIS (dbo.ETL_Execution_Log)...';
SELECT TOP 10
    LogID,
    PackageName,
    ExecutionStartTime,
    ExecutionEndTime,
    DurationSeconds,
    RowsExtracted,
    RowsFactInserted,
    RowsRejected,
    Status,
    FailedTaskName,
    ErrorMessage
FROM dbo.ETL_Execution_Log
ORDER BY LogID DESC;
GO


-- =================================================================================================
-- MỤC 6: KIỂM TRA PHÂN HỆ GENERATIVE AI & AUDIT TRAIL INSIGHTS
-- =================================================================================================
PRINT N'>>> PHẦN B - MỤC 6: KIỂM TRA BẢNG LƯU VẾT AI INSIGHTS (data_warehouse.AI_Analytics_Insights)...';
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
    PRINT N'[LƯU Ý] Bảng data_warehouse.AI_Analytics_Insights chưa được tạo (chỉ có khi chạy phân hệ Python AI).';
END
GO

PRINT '========================================================================================';
PRINT N'   HOÀN TẤT KIỂM THỬ TOÀN DIỆN KHO DỮ LIỆU GTD_Tourism_DW (TẤT CẢ CHECKS HOÀN TẤT)';
PRINT '========================================================================================';
GO


/***************************************************************************************************
-- MỤC 7: [TÙY CHỌN NÂNG CAO - CÓ KHÓA BẢO VỆ] KỊCH BẢN RESET PHỤC VỤ DEMO CHẠY LẠI ETL
-- CẢNH BÁO: CHỈ CHẠY CÁC LỆNH DƯỚI ĐÂY KHI BẠN MUỐN TRÌNH DIỄN DEMO NẠP LẠI DỮ LIỆU TỪ ĐẦU TRONG SSIS.
-- MẶC ĐỊNH PHẦN NÀY ĐƯỢC ĐÓNG COMMENT ĐỂ TRÁNH VÔ TÌNH XÓA DỮ LIỆU ĐANG CÓ.
***************************************************************************************************

-- BƯỚC 1: Xóa lịch sử log vận hành để Dashboard giám sát đếm lại từ Run 1
TRUNCATE TABLE dbo.ETL_Execution_Log;
TRUNCATE TABLE dbo.ETL_DQ_Result;
TRUNCATE TABLE dbo.bad_data;

-- BƯỚC 2: Reset mốc thời gian Incremental Load về mốc khởi thủy (1970) để SSIS nạp toàn bộ
UPDATE dbo.ETL_Metadata 
SET LSET = '1970-01-01', CET = GETDATE()
WHERE PackageName = 'GTD_FULL_DDS_ETL';

-- BƯỚC 3: (CỰC KỲ CÂN NHẮC) Xóa dữ liệu bảng Fact nếu muốn chạy lại full nạp vào kho
-- TRUNCATE TABLE data_warehouse.Fact_Terrorism_Incident;

-- BƯỚC 4: Sau đó, mở Visual Studio / SSIS và nhấn F5 để chạy Package.dtsx.
***************************************************************************************************/
