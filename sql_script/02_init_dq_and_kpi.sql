/***************************************************************************************************
MỤC ĐÍCH: 
    1. Tinh chỉnh cấu hình cơ sở dữ liệu GTD_Tourism_DW:
       - Cấu hình MAXDOP = 1 chống deadlock đa luồng trong SSIS.
       - Đảm bảo cột eventid trong staging cho phép NULL (để Rule R01 bắt được lỗi bản ghi trống ID).
       - Đảm bảo bảng dbo.ETL_Execution_Log có cột RowsRejected để ghi nhận số dòng bị cách ly.
    2. Khởi tạo toàn bộ khung kiểm soát chất lượng dữ liệu (Data Quality Framework):
       - Bảng lưu trữ quy tắc cấu hình: dbo.ETL_DQ_Rule
       - Bảng cách ly dữ liệu rác: dbo.bad_data (lưu chuỗi JSON gốc phục vụ đối soát và khôi phục)
       - Bảng lưu lịch sử đánh giá từng rule: dbo.ETL_DQ_Result
       - Thủ tục kiểm duyệt cú pháp & thêm/sửa rule an toàn: dbo.usp_DQ_Rule_Upsert (Guardrail & Dry-Run)
       - Động cơ thực thi kiểm tra chất lượng dữ liệu: dbo.usp_ETL_Apply_DQ_Rules
    3. Khởi tạo khung chỉ số KPI động có phiên bản (Configurable & Versioned KPI Framework):
       - Bảng định nghĩa KPI theo phiên bản: dbo.KPI_Definition (lưu ChangeNote phục vụ giải thích AI)
       - Bảng kết quả tính toán KPI: dbo.KPI_Result
       - Thủ tục quản lý phiên bản KPI: dbo.usp_KPI_Upsert (tự tăng Version khi đổi công thức)
       - Thủ tục tính toán KPI động đa phiên bản: dbo.usp_KPI_Calculate
    4. Nạp sẵn 16 Rule kiểm soát chất lượng dữ liệu chuẩn và 8 định nghĩa KPI mẫu (Version 1).
***************************************************************************************************/

USE [GTD_Tourism_DW];
GO

------------------------------------------
PRINT N'1. TINH CHỈNH CẤU HÌNH CSDL & CÁC CỘT HỖ TRỢ TRONG [GTD_Tourism_DW]';

-- 1.1. Cấu hình chống deadlock đa luồng SSIS
ALTER DATABASE SCOPED CONFIGURATION SET MAXDOP = 1;
GO

-- 1.2. Đảm bảo cột eventid trong Staging cho phép NULL (để Rule R01 bắt được dòng rỗng)
IF EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS 
    WHERE TABLE_SCHEMA = 'staging' AND TABLE_NAME = 'gtd_raw' AND COLUMN_NAME = 'eventid' AND IS_NULLABLE = 'NO'
)
BEGIN
    ALTER TABLE staging.gtd_raw ALTER COLUMN eventid BIGINT NULL;
    PRINT N'>> Đã cập nhật staging.gtd_raw.eventid cho phép NULL.';
END
GO

-- 1.3. Đảm bảo bảng dbo.ETL_Execution_Log có cột RowsRejected
IF NOT EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS 
    WHERE TABLE_NAME = 'ETL_Execution_Log' AND COLUMN_NAME = 'RowsRejected'
)
BEGIN
    ALTER TABLE dbo.ETL_Execution_Log ADD RowsRejected INT NULL CONSTRAINT DF_Log_RowsRejected DEFAULT 0;
    PRINT N'>> Đã bổ sung cột RowsRejected vào bảng dbo.ETL_Execution_Log.';
END
GO

------------------------------------------
PRINT N'2. KHỞI TẠO CÁC BẢNG DATA QUALITY (ETL_DQ_Rule, bad_data, ETL_DQ_Result)';

-- 2.1. Bảng lưu trữ quy tắc chất lượng dữ liệu (DQ Rules)
IF OBJECT_ID('dbo.ETL_DQ_Rule', 'U') IS NOT NULL DROP TABLE dbo.ETL_DQ_Rule;
GO
CREATE TABLE dbo.ETL_DQ_Rule (
    RuleID          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ETL_DQ_Rule PRIMARY KEY,
    RuleCode        VARCHAR(30)   NOT NULL CONSTRAINT UQ_ETL_DQ_Rule_Code UNIQUE,
    RuleName        NVARCHAR(200) NOT NULL,
    ValidCondition  NVARCHAR(1000) NOT NULL,
    Action          VARCHAR(10)   NOT NULL CONSTRAINT CK_ETL_DQ_Rule_Action CHECK (Action IN ('REJECT', 'FIX', 'WARN')),
    FixColumn       SYSNAME       NULL,
    FixExpression   NVARCHAR(500) NULL,
    Priority        INT           NOT NULL CONSTRAINT DF_ETL_DQ_Rule_Priority DEFAULT 100,
    IsActive        BIT           NOT NULL CONSTRAINT DF_ETL_DQ_Rule_Active DEFAULT 1,
    Description     NVARCHAR(500) NULL,
    CreatedAt       DATETIME      NOT NULL CONSTRAINT DF_ETL_DQ_Rule_CreatedAt DEFAULT GETDATE(),
    UpdatedAt       DATETIME      NULL
);
GO

-- 2.2. Bảng cách ly dữ liệu rác (dbo.bad_data)
IF OBJECT_ID('dbo.bad_data', 'U') IS NOT NULL DROP TABLE dbo.bad_data;
GO
CREATE TABLE dbo.bad_data (
    BadDataID       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_bad_data PRIMARY KEY,
    RunID           UNIQUEIDENTIFIER NOT NULL,
    LogID           INT           NULL,
    RuleCode        VARCHAR(30)   NOT NULL,
    RuleName        NVARCHAR(200) NULL,
    EventID         BIGINT        NULL,
    IYear           INT           NULL,
    CountryTxt      NVARCHAR(255) NULL,
    GName           NVARCHAR(255) NULL,
    RejectReason    NVARCHAR(1200) NOT NULL,
    RawRowJSON      NVARCHAR(MAX) NULL,
    RejectedAt      DATETIME      NOT NULL CONSTRAINT DF_bad_data_RejectedAt DEFAULT GETDATE()
);
GO

-- 2.3. Bảng lưu lịch sử đánh giá từng rule (dbo.ETL_DQ_Result)
IF OBJECT_ID('dbo.ETL_DQ_Result', 'U') IS NOT NULL DROP TABLE dbo.ETL_DQ_Result;
GO
CREATE TABLE dbo.ETL_DQ_Result (
    ResultID        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ETL_DQ_Result PRIMARY KEY,
    RunID           UNIQUEIDENTIFIER NOT NULL,
    LogID           INT           NULL,
    RuleCode        VARCHAR(30)   NOT NULL,
    RuleName        NVARCHAR(200) NULL,
    Action          VARCHAR(10)   NOT NULL,
    RowsChecked     INT           NOT NULL,
    RowsFailed      INT           NOT NULL,
    Outcome         NVARCHAR(40)  NOT NULL,
    ErrorMessage    NVARCHAR(MAX) NULL,
    ExecutedAt      DATETIME      NOT NULL CONSTRAINT DF_ETL_DQ_Result_at DEFAULT GETDATE()
);
GO

------------------------------------------
PRINT N'3. KHỞI TẠO CÁC BẢNG CONFIGURABLE & VERSIONED KPI (KPI_Definition, KPI_Result)';

-- 3.1. Bảng định nghĩa KPI có phiên bản (Versioned KPIs)
IF OBJECT_ID('dbo.KPI_Definition', 'U') IS NOT NULL DROP TABLE dbo.KPI_Definition;
GO
CREATE TABLE dbo.KPI_Definition (
    KPIID           INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KPI_Definition PRIMARY KEY,
    KPICode         VARCHAR(50)   NOT NULL,
    Version         INT           NOT NULL,
    KPIName         NVARCHAR(200) NOT NULL,
    Expression      NVARCHAR(2000) NOT NULL,
    FilterCondition NVARCHAR(1000) NULL,
    Unit            NVARCHAR(20)  NULL,
    Description     NVARCHAR(1000) NULL,
    ChangeNote      NVARCHAR(500) NULL,
    EffectiveFrom   DATETIME      NOT NULL CONSTRAINT DF_KPI_Def_From DEFAULT GETDATE(),
    EffectiveTo     DATETIME      NULL,
    IsActive        BIT           NOT NULL CONSTRAINT DF_KPI_Def_Active DEFAULT 1,
    CONSTRAINT UQ_KPI_Definition UNIQUE (KPICode, Version)
);
GO

-- 3.2. Bảng lưu trữ lịch sử kết quả tính toán KPI
IF OBJECT_ID('dbo.KPI_Result', 'U') IS NOT NULL DROP TABLE dbo.KPI_Result;
GO
CREATE TABLE dbo.KPI_Result (
    ResultID        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KPI_Result PRIMARY KEY,
    KPICode         VARCHAR(50)   NOT NULL,
    Version         INT           NOT NULL,
    KPIValue        DECIMAL(18,4) NULL,
    YearFrom        INT           NULL,
    YearTo          INT           NULL,
    CalculatedAt    DATETIME      NOT NULL CONSTRAINT DF_KPI_Result_at DEFAULT GETDATE()
);
GO

PRINT '========================================================================================';
PRINT N'4. KHỞI TẠO CÁC STORED PROCEDURES DATA QUALITY (usp_DQ_Rule_Upsert, usp_ETL_Apply_DQ_Rules)';
PRINT '========================================================================================';
GO

-- 4.1. Thủ tục thêm / sửa / gỡ Rule (Có kiểm duyệt cú pháp Guardrail)
CREATE OR ALTER PROCEDURE dbo.usp_DQ_Rule_Upsert
    @RuleCode       VARCHAR(30),
    @RuleName       NVARCHAR(200),
    @ValidCondition NVARCHAR(1000),
    @Action         VARCHAR(10),
    @FixColumn      SYSNAME = NULL,
    @FixExpression  NVARCHAR(500) = NULL,
    @Priority       INT = 100,
    @IsActive       BIT = 1,
    @Description    NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @Action = UPPER(LTRIM(RTRIM(@Action)));
    SET @FixColumn = NULLIF(LTRIM(RTRIM(@FixColumn)), '');
    SET @FixExpression = NULLIF(LTRIM(RTRIM(@FixExpression)), '');

    IF @Action NOT IN ('REJECT','FIX','WARN')
        THROW 50001, N'Action phải là REJECT, FIX hoặc WARN.', 1;
    IF @Action = 'FIX' AND (@FixColumn IS NULL OR @FixExpression IS NULL)
        THROW 50002, N'Rule FIX bắt buộc có FixColumn và FixExpression.', 1;

    IF @ValidCondition LIKE N'%;%' OR @ValidCondition LIKE N'%--%' OR @ValidCondition LIKE N'%/*%'
       OR @FixExpression LIKE N'%;%' OR @FixExpression LIKE N'%--%'
        THROW 50003, N'Điều kiện không được chứa ; -- /* (chỉ cho phép một biểu thức điều kiện an toàn).', 1;

    -- Kiểm duyệt cú pháp T-SQL thực tế trên staging.gtd_raw
    DECLARE @t NVARCHAR(MAX) = N'SELECT TOP 0 1 FROM staging.gtd_raw s WHERE CASE WHEN (' + @ValidCondition + N') THEN 0 ELSE 1 END = 1';
    BEGIN TRY
        EXEC sys.sp_executesql @t;
        IF @Action = 'FIX'
        BEGIN
            SET @t = N'SELECT TOP 0 ' + QUOTENAME(@FixColumn) + N' = (' + @FixExpression + N') FROM staging.gtd_raw s';
            EXEC sys.sp_executesql @t;
        END
    END TRY
    BEGIN CATCH
        DECLARE @m NVARCHAR(2000) = N'Rule ' + @RuleCode + N' không hợp lệ: ' + ERROR_MESSAGE();
        THROW 50004, @m, 1;
    END CATCH

    -- Lưu hoặc cập nhật Rule
    IF EXISTS (SELECT 1 FROM dbo.ETL_DQ_Rule WHERE RuleCode = @RuleCode)
        UPDATE dbo.ETL_DQ_Rule
        SET RuleName = @RuleName, ValidCondition = @ValidCondition, Action = @Action,
            FixColumn = @FixColumn, FixExpression = @FixExpression, Priority = @Priority,
            IsActive = @IsActive, Description = @Description, UpdatedAt = GETDATE()
        WHERE RuleCode = @RuleCode;
    ELSE
        INSERT INTO dbo.ETL_DQ_Rule (RuleCode, RuleName, ValidCondition, Action, FixColumn, FixExpression, Priority, IsActive, Description)
        VALUES (@RuleCode, @RuleName, @ValidCondition, @Action, @FixColumn, @FixExpression, @Priority, @IsActive, @Description);
END
GO

-- 4.2. Động cơ áp dụng DQ Rules trong quy trình SSIS ETL
CREATE OR ALTER PROCEDURE dbo.usp_ETL_Apply_DQ_Rules
    @LogID  INT = NULL,
    @Since  DATETIME = NULL,
    @DryRun BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @RunID UNIQUEIDENTIFIER = NEWID();
    IF @LogID IS NULL
        SELECT @LogID = MAX(LogID) FROM dbo.ETL_Execution_Log WHERE Status = N'RUNNING';
    IF @Since IS NULL
        SELECT @Since = ISNULL(MAX(LSET), '1900-01-01') FROM dbo.ETL_Metadata WHERE PackageName = 'GTD_FULL_DDS_ETL';

    DECLARE @RuleCode VARCHAR(30), @RuleName NVARCHAR(200), @Cond NVARCHAR(1000), @Action VARCHAR(10),
            @FixCol SYSNAME, @FixExpr NVARCHAR(500),
            @Sql NVARCHAR(MAX), @Bad NVARCHAR(1500), @Checked INT, @Failed INT,
            @TotalRejected INT = 0, @Outcome NVARCHAR(40), @Reason NVARCHAR(1200);

    DECLARE c CURSOR LOCAL FAST_FORWARD FOR
        SELECT RuleCode, RuleName, ValidCondition, Action, FixColumn, FixExpression
        FROM dbo.ETL_DQ_Rule WHERE IsActive = 1 ORDER BY Priority, RuleID;
    OPEN c;
    FETCH NEXT FROM c INTO @RuleCode, @RuleName, @Cond, @Action, @FixCol, @FixExpr;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            SET @Bad = N's.LastModifiedDate > @Since AND CASE WHEN (' + @Cond + N') THEN 0 ELSE 1 END = 1';

            SET @Sql = N'SELECT @c = COUNT(*) FROM staging.gtd_raw s WHERE s.LastModifiedDate > @Since';
            EXEC sys.sp_executesql @Sql, N'@Since DATETIME, @c INT OUTPUT', @Since = @Since, @c = @Checked OUTPUT;
            SET @Sql = N'SELECT @f = COUNT(*) FROM staging.gtd_raw s WHERE ' + @Bad;
            EXEC sys.sp_executesql @Sql, N'@Since DATETIME, @f INT OUTPUT', @Since = @Since, @f = @Failed OUTPUT;

            IF @DryRun = 1
                SET @Outcome = CASE WHEN @Failed = 0 THEN N'PASSED'
                                    WHEN @Action = 'REJECT' THEN N'WOULD_REJECT'
                                    WHEN @Action = 'FIX' THEN N'WOULD_FIX' ELSE N'WOULD_WARN' END;
            ELSE IF @Failed = 0
                SET @Outcome = N'PASSED';
            ELSE
            BEGIN
                BEGIN TRAN;
                IF @Action = 'REJECT'
                BEGIN
                    SET @Reason = @RuleName + N' | điều kiện hợp lệ: ' + @Cond;
                    SET @Sql = N'
                        INSERT INTO dbo.bad_data (RunID, LogID, RuleCode, RuleName, EventID, IYear, CountryTxt, GName, RejectReason, RawRowJSON)
                        SELECT @RunID, @LogID, @RuleCode, @RuleName, s.eventid, s.iyear, s.country_txt, s.gname, @Reason,
                               (SELECT s.* FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
                        FROM staging.gtd_raw s WHERE ' + @Bad + N';
                        DELETE s FROM staging.gtd_raw s WHERE ' + @Bad + N';';
                    EXEC sys.sp_executesql @Sql,
                        N'@Since DATETIME, @RunID UNIQUEIDENTIFIER, @LogID INT, @RuleCode VARCHAR(30), @RuleName NVARCHAR(200), @Reason NVARCHAR(1200)',
                        @Since = @Since, @RunID = @RunID, @LogID = @LogID, @RuleCode = @RuleCode, @RuleName = @RuleName, @Reason = @Reason;
                    SET @TotalRejected += @Failed;
                    SET @Outcome = N'REJECTED';
                END
                ELSE IF @Action = 'FIX'
                BEGIN
                    SET @Sql = N'UPDATE s SET ' + QUOTENAME(@FixCol) + N' = (' + @FixExpr + N') FROM staging.gtd_raw s WHERE ' + @Bad;
                    EXEC sys.sp_executesql @Sql, N'@Since DATETIME', @Since = @Since;
                    SET @Outcome = N'FIXED';
                END
                ELSE
                    SET @Outcome = N'WARNED';
                COMMIT;
            END

            INSERT INTO dbo.ETL_DQ_Result (RunID, LogID, RuleCode, RuleName, Action, RowsChecked, RowsFailed, Outcome)
            VALUES (@RunID, @LogID, @RuleCode, @RuleName, @Action, @Checked, @Failed, @Outcome);
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK;
            DECLARE @err NVARCHAR(MAX) = ERROR_MESSAGE();
            INSERT INTO dbo.ETL_DQ_Result (RunID, LogID, RuleCode, RuleName, Action, RowsChecked, RowsFailed, Outcome, ErrorMessage)
            VALUES (@RunID, @LogID, @RuleCode, @RuleName, @Action, 0, 0, N'ERROR', @err);
            CLOSE c; DEALLOCATE c;
            DECLARE @msg NVARCHAR(2000) = N'DQ rule ' + @RuleCode + N' lỗi: ' + @err;
            THROW 50010, @msg, 1;
        END CATCH

        FETCH NEXT FROM c INTO @RuleCode, @RuleName, @Cond, @Action, @FixCol, @FixExpr;
    END
    CLOSE c; DEALLOCATE c;

    IF @DryRun = 0 AND @LogID IS NOT NULL
        UPDATE dbo.ETL_Execution_Log SET RowsRejected = RowsRejected + @TotalRejected WHERE LogID = @LogID;

    SELECT RuleCode, RuleName, Action, RowsChecked, RowsFailed, Outcome
    FROM dbo.ETL_DQ_Result WHERE RunID = @RunID ORDER BY ResultID;
END
GO

PRINT '========================================================================================';
PRINT N'5. KHỞI TẠO CÁC STORED PROCEDURES KPI (usp_KPI_Upsert, usp_KPI_Calculate)';
PRINT '========================================================================================';
GO

-- 5.1. Thủ tục thêm / cập nhật định nghĩa KPI (Quản lý đa phiên bản Versioning)
CREATE OR ALTER PROCEDURE dbo.usp_KPI_Upsert
    @KPICode         VARCHAR(50),
    @KPIName         NVARCHAR(200),
    @Expression      NVARCHAR(2000),
    @FilterCondition NVARCHAR(1000) = NULL,
    @Unit            NVARCHAR(20) = NULL,
    @Description     NVARCHAR(1000) = NULL,
    @ChangeNote      NVARCHAR(500) = NULL,
    @IsActive        BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET @FilterCondition = NULLIF(LTRIM(RTRIM(@FilterCondition)), '');

    IF @Expression LIKE N'%;%' OR @Expression LIKE N'%--%' OR @Expression LIKE N'%/*%'
       OR @FilterCondition LIKE N'%;%' OR @FilterCondition LIKE N'%--%'
        THROW 50021, N'Expression/Filter không được chứa ; -- /*.', 1;

    -- Kiểm duyệt cú pháp công thức trên Star Schema
    DECLARE @t NVARCHAR(MAX) = N'SELECT TOP 0 CAST((' + @Expression + N') AS DECIMAL(18,4))
        FROM data_warehouse.Fact_Terrorism_Incident f
        JOIN data_warehouse.Dim_Date d ON d.DateKey = f.DateKey
        JOIN data_warehouse.Dim_Location l ON l.LocationKey = f.LocationKey
        JOIN data_warehouse.Dim_Target t ON t.TargetKey = f.TargetKey
        JOIN data_warehouse.Dim_Attack a ON a.AttackKey = f.AttackKey
        JOIN data_warehouse.Dim_Weapon w ON w.WeaponKey = f.WeaponKey
        JOIN data_warehouse.Dim_Perpetrator p ON p.PerpetratorKey = f.PerpetratorKey
        JOIN data_warehouse.Dim_Nationality n ON n.NationalityKey = f.NationalityKey
        WHERE ' + ISNULL(N'(' + @FilterCondition + N')', N'1 = 1');
    BEGIN TRY
        EXEC sys.sp_executesql @t;
    END TRY
    BEGIN CATCH
        DECLARE @m NVARCHAR(2000) = N'KPI ' + @KPICode + N' không hợp lệ: ' + ERROR_MESSAGE();
        THROW 50022, @m, 1;
    END CATCH

    DECLARE @CurVer INT, @CurExpr NVARCHAR(2000), @CurFilter NVARCHAR(1000), @MaxVer INT;
    SELECT @MaxVer = MAX(Version) FROM dbo.KPI_Definition WHERE KPICode = @KPICode;
    SELECT @CurVer = Version, @CurExpr = Expression, @CurFilter = FilterCondition
    FROM dbo.KPI_Definition WHERE KPICode = @KPICode AND EffectiveTo IS NULL;

    IF @IsActive = 0
    BEGIN
        UPDATE dbo.KPI_Definition SET EffectiveTo = GETDATE(), IsActive = 0
        WHERE KPICode = @KPICode AND EffectiveTo IS NULL;
        RETURN;
    END

    IF @CurVer IS NULL
        INSERT INTO dbo.KPI_Definition (KPICode, Version, KPIName, Expression, FilterCondition, Unit, Description, ChangeNote)
        VALUES (@KPICode, ISNULL(@MaxVer, 0) + 1, @KPIName, @Expression, @FilterCondition, @Unit, @Description,
                ISNULL(@ChangeNote, CASE WHEN @MaxVer IS NULL THEN N'Định nghĩa ban đầu' ELSE N'Kích hoạt lại KPI' END));
    ELSE IF @CurExpr <> @Expression OR ISNULL(@CurFilter, N'') <> ISNULL(@FilterCondition, N'')
    BEGIN
        UPDATE dbo.KPI_Definition SET EffectiveTo = GETDATE() WHERE KPICode = @KPICode AND Version = @CurVer;
        INSERT INTO dbo.KPI_Definition (KPICode, Version, KPIName, Expression, FilterCondition, Unit, Description, ChangeNote)
        VALUES (@KPICode, @CurVer + 1, @KPIName, @Expression, @FilterCondition, @Unit, @Description,
                ISNULL(@ChangeNote, N'Thay đổi công thức tính'));
    END
    ELSE
        UPDATE dbo.KPI_Definition
        SET KPIName = @KPIName, Unit = @Unit, Description = @Description
        WHERE KPICode = @KPICode AND Version = @CurVer;
END
GO

-- 5.2. Thủ tục tính toán KPI động từ bảng định nghĩa (Hỗ trợ đa phiên bản AllVersions)
CREATE OR ALTER PROCEDURE dbo.usp_KPI_Calculate
    @KPICode     VARCHAR(50) = NULL,
    @AllVersions BIT = 0,
    @YearFrom    INT = NULL,
    @YearTo      INT = NULL,
    @Save        BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    CREATE TABLE #r (
        KPICode VARCHAR(50), 
        Version INT, 
        KPIName NVARCHAR(200), 
        Unit NVARCHAR(20),
        KPIValue DECIMAL(18,4), 
        IsCurrent BIT, 
        Expression NVARCHAR(2000), 
        FilterCondition NVARCHAR(1000), 
        ChangeNote NVARCHAR(500)
    );

    DECLARE @Code VARCHAR(50), @Ver INT, @Name NVARCHAR(200), @Unit NVARCHAR(20), @Expr NVARCHAR(2000),
            @Filter NVARCHAR(1000), @Cur BIT, @Note NVARCHAR(500), @Sql NVARCHAR(MAX), @From NVARCHAR(MAX), 
            @Txt NVARCHAR(4000), @V DECIMAL(18,4);

    DECLARE c CURSOR LOCAL FAST_FORWARD FOR
        SELECT KPICode, Version, KPIName, Unit, Expression, FilterCondition, 
               CASE WHEN EffectiveTo IS NULL THEN 1 ELSE 0 END, ChangeNote
        FROM dbo.KPI_Definition
        WHERE (@KPICode IS NULL OR KPICode = @KPICode)
          AND (@AllVersions = 1 OR (EffectiveTo IS NULL AND IsActive = 1))
        ORDER BY KPICode, Version;
    OPEN c;
    FETCH NEXT FROM c INTO @Code, @Ver, @Name, @Unit, @Expr, @Filter, @Cur, @Note;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @Txt = N' ' + @Expr + N' ' + ISNULL(@Filter, N'');
        SET @From = N' FROM data_warehouse.Fact_Terrorism_Incident f';
        IF PATINDEX(N'%[^A-Za-z0-9_]d.%', @Txt) > 0 OR @YearFrom IS NOT NULL OR @YearTo IS NOT NULL SET @From += N' JOIN data_warehouse.Dim_Date d ON d.DateKey = f.DateKey';
        IF PATINDEX(N'%[^A-Za-z0-9_]l.%', @Txt) > 0 SET @From += N' JOIN data_warehouse.Dim_Location l ON l.LocationKey = f.LocationKey';
        IF PATINDEX(N'%[^A-Za-z0-9_]t.%', @Txt) > 0 SET @From += N' JOIN data_warehouse.Dim_Target t ON t.TargetKey = f.TargetKey';
        IF PATINDEX(N'%[^A-Za-z0-9_]a.%', @Txt) > 0 SET @From += N' JOIN data_warehouse.Dim_Attack a ON a.AttackKey = f.AttackKey';
        IF PATINDEX(N'%[^A-Za-z0-9_]w.%', @Txt) > 0 SET @From += N' JOIN data_warehouse.Dim_Weapon w ON w.WeaponKey = f.WeaponKey';
        IF PATINDEX(N'%[^A-Za-z0-9_]p.%', @Txt) > 0 SET @From += N' JOIN data_warehouse.Dim_Perpetrator p ON p.PerpetratorKey = f.PerpetratorKey';
        IF PATINDEX(N'%[^A-Za-z0-9_]n.%', @Txt) > 0 SET @From += N' JOIN data_warehouse.Dim_Nationality n ON n.NationalityKey = f.NationalityKey';

        SET @Sql = N'SELECT @v = CAST((' + @Expr + N') AS DECIMAL(18,4))' + @From + N' WHERE 1 = 1'
                 + ISNULL(N' AND (' + @Filter + N')', N'')
                 + CASE WHEN @YearFrom IS NOT NULL THEN N' AND d.[Year] >= ' + CAST(@YearFrom AS NVARCHAR(10)) ELSE N'' END
                 + CASE WHEN @YearTo   IS NOT NULL THEN N' AND d.[Year] <= ' + CAST(@YearTo   AS NVARCHAR(10)) ELSE N'' END;
        EXEC sys.sp_executesql @Sql, N'@v DECIMAL(18,4) OUTPUT', @v = @V OUTPUT;

        INSERT INTO #r VALUES (@Code, @Ver, @Name, @Unit, @V, @Cur, @Expr, @Filter, @Note);
        IF @Save = 1
            INSERT INTO dbo.KPI_Result (KPICode, Version, KPIValue, YearFrom, YearTo) VALUES (@Code, @Ver, @V, @YearFrom, @YearTo);

        FETCH NEXT FROM c INTO @Code, @Ver, @Name, @Unit, @Expr, @Filter, @Cur, @Note;
    END
    CLOSE c; DEALLOCATE c;

    SELECT KPICode, Version, KPIName, KPIValue, Unit, IsCurrent, ChangeNote, Expression, FilterCondition
    FROM #r ORDER BY KPICode, Version;
END
GO

------------------------------------------
PRINT N'6. NẠP DỮ LIỆU CẤU HÌNH BAN ĐẦU: 16 DQ RULES VÀ 8 ĐỊNH NGHĨA KPIS';

-- 6.1. Đăng ký 16 DQ Rules chuẩn
EXEC dbo.usp_DQ_Rule_Upsert 'R01', N'EVENTID_NOT_NULL', N'eventid IS NOT NULL AND eventid > 0', 'REJECT', NULL, NULL, 10, 1, N'Mã sự cố không được rỗng hoặc 0';
EXEC dbo.usp_DQ_Rule_Upsert 'R02', N'EVENTID_LENGTH_12', N'LEN(CAST(eventid AS VARCHAR(20))) = 12', 'REJECT', NULL, NULL, 20, 1, N'EventID chuẩn GTD phải đủ 12 chữ số';
EXEC dbo.usp_DQ_Rule_Upsert 'R03', N'YEAR_IN_RANGE', N'iyear BETWEEN 1970 AND 2017', 'REJECT', NULL, NULL, 30, 1, N'Năm nằm trong khoảng 1970-2017';
EXEC dbo.usp_DQ_Rule_Upsert 'R04', N'MONTH_IN_RANGE', N'imonth BETWEEN 0 AND 12', 'REJECT', NULL, NULL, 40, 1, N'Tháng từ 0 đến 12';
EXEC dbo.usp_DQ_Rule_Upsert 'R05', N'DAY_IN_RANGE', N'iday BETWEEN 0 AND 31', 'REJECT', NULL, NULL, 50, 1, N'Ngày từ 0 đến 31';
EXEC dbo.usp_DQ_Rule_Upsert 'R06', N'LATITUDE_IN_RANGE', N'latitude IS NULL OR latitude BETWEEN -90 AND 90', 'REJECT', NULL, NULL, 60, 1, N'Vĩ độ trong [-90, 90]';
EXEC dbo.usp_DQ_Rule_Upsert 'R07', N'LONGITUDE_MISSING_DECIMAL_FIX', N'longitude IS NULL OR longitude BETWEEN -180 AND 180', 'FIX', 'longitude', 'longitude / 1000000.0', 65, 1, N'Tự sửa kinh độ bị mất dấu thập phân';
EXEC dbo.usp_DQ_Rule_Upsert 'R08', N'COUNTRY_NOT_BLANK', N'country_txt IS NOT NULL AND LTRIM(RTRIM(country_txt)) <> ''''', 'REJECT', NULL, NULL, 70, 1, N'Tên quốc gia không được rỗng';
EXEC dbo.usp_DQ_Rule_Upsert 'R09', N'SUCCESS_FLAG_0_1', N'success IN (0, 1)', 'REJECT', NULL, NULL, 80, 1, N'Cờ success chỉ nhận 0 hoặc 1';
EXEC dbo.usp_DQ_Rule_Upsert 'R10', N'TARGET_TYPE_1_TO_22', N'targtype1 BETWEEN 1 AND 22', 'REJECT', NULL, NULL, 90, 1, N'Mã loại mục tiêu từ 1 đến 22';
EXEC dbo.usp_DQ_Rule_Upsert 'R11', N'NKILL_NEGATIVE_FIX', N'nkill IS NULL OR nkill >= 0', 'FIX', 'nkill', '0', 110, 1, N'Chuyển số chết âm (-99) thành 0';
EXEC dbo.usp_DQ_Rule_Upsert 'R12', N'NWOUND_NEGATIVE_FIX', N'nwound IS NULL OR nwound >= 0', 'FIX', 'nwound', '0', 120, 1, N'Chuyển số bị thương âm (-99) thành 0';
EXEC dbo.usp_DQ_Rule_Upsert 'R13', N'PROPVALUE_UNKNOWN_CODE_FIX', N'propvalue IS NULL OR propvalue >= 0', 'FIX', 'propvalue', '0', 130, 1, N'Chuyển giá trị thiệt hại âm (-99) thành 0';
EXEC dbo.usp_DQ_Rule_Upsert 'R14', N'NHOSTKID_UNKNOWN_CODE_FIX', N'nhostkid IS NULL OR nhostkid >= 0', 'FIX', 'nhostkid', '0', 140, 1, N'Chuyển số con tin âm (-99) thành 0';
EXEC dbo.usp_DQ_Rule_Upsert 'R15', N'CASUALTY_OUTLIER_REVIEW', N'ISNULL(nkill, 0) < 100', 'WARN', NULL, NULL, 200, 1, N'Cảnh báo sự cố có thương vong lớn >= 100 người';
EXEC dbo.usp_DQ_Rule_Upsert 'R16', N'TERRORIST_DEATHS_GT_TOTAL', N'ISNULL(nkillter, 0) <= ISNULL(nkill, 0)', 'WARN', NULL, NULL, 210, 1, N'Cảnh báo số thủ phạm chết lớn hơn tổng số chết';
GO

-- 6.2. Đăng ký 8 Định nghĩa KPI cốt lõi (Version 1)
EXEC dbo.usp_KPI_Upsert 'TOTAL_INCIDENTS', N'Tổng số sự cố', N'SUM(f.IncidentCount)', NULL, N'vụ', N'Mỗi dòng Fact = 1 sự cố';
EXEC dbo.usp_KPI_Upsert 'TOTAL_CASUALTIES', N'Tổng thương vong', N'SUM(f.TotalCasualties)', NULL, N'người', N'Killed + Wounded, gồm cả thủ phạm';
EXEC dbo.usp_KPI_Upsert 'AVG_KILLED_PER_INCIDENT', N'Số người chết TB / vụ', N'SUM(CAST(f.TotalKilled AS FLOAT)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0)', NULL, N'người/vụ', N'Tổng chết chia tổng số vụ';
EXEC dbo.usp_KPI_Upsert 'SUCCESS_RATE_PCT', N'Tỷ lệ tấn công thành công', N'100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(COUNT(*), 0)', NULL, N'%', N'% sự cố có success = 1';
EXEC dbo.usp_KPI_Upsert 'TOURISM_INCIDENTS', N'Sự cố nhắm vào Du lịch - Hàng không', N'SUM(CASE WHEN t.TourismSector <> N''Non-Tourism Baseline'' THEN f.IncidentCount ELSE 0 END)', NULL, N'vụ', N'Nhóm mục tiêu du lịch và hàng không';
EXEC dbo.usp_KPI_Upsert 'TOURISM_SHARE_PCT', N'Tỷ trọng sự cố Du lịch - Hàng không', N'100.0 * SUM(CASE WHEN t.TourismSector <> N''Non-Tourism Baseline'' THEN f.IncidentCount ELSE 0 END) / NULLIF(SUM(f.IncidentCount), 0)', NULL, N'%', N'Tourism incidents / tổng sự cố';
EXEC dbo.usp_KPI_Upsert 'PROPERTY_DAMAGE_RATE_PCT', N'Tỷ lệ gây thiệt hại tài sản', N'100.0 * SUM(CAST(f.IsPropertyDamaged AS INT)) / NULLIF(COUNT(*), 0)', NULL, N'%', N'% sự cố có property = 1';
EXEC dbo.usp_KPI_Upsert 'HOSTAGE_INCIDENTS', N'Số vụ bắt cóc / con tin', N'SUM(CAST(f.IsHostageKidnapping AS INT))', NULL, N'vụ', N'Số sự cố có ishostkid = 1';
GO

------------------------------------------
PRINT N'HOÀN TẤT KHỞI TẠO KHUNG DATA QUALITY & CONFIGURABLE KPI CHO [GTD_Tourism_DW]!';
PRINT N'- Đã cấu hình MAXDOP = 1, eventid NULL, RowsRejected column.';
PRINT N'- Đã tạo đầy đủ bảng và stored procedures DQ Rules & Versioned KPIs.';
PRINT N'- Đã nạp sẵn 16 DQ Rules và 8 KPI Definitions.';
GO
