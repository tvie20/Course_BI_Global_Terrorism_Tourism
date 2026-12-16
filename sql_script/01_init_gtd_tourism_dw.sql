USE master;
GO

IF DB_ID('GTD_Tourism_DW') IS NULL
BEGIN
    CREATE DATABASE [GTD_Tourism_DW];
END
GO

USE [GTD_Tourism_DW];
GO

-- Cấu hình chống deadlock đa luồng SSIS
ALTER DATABASE SCOPED CONFIGURATION SET MAXDOP = 1;
GO

-- KHỞI TẠO CÁC SCHEMA
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'staging')
    EXEC('CREATE SCHEMA [staging]');
GO

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'data_warehouse')
    EXEC('CREATE SCHEMA [data_warehouse]');
GO

-- XÓA CÁC BẢNG CŨ (NẾU TỒN TẠI) ĐỂ LÀM MỚI CẤU TRÚC
IF OBJECT_ID('dbo.vw_Source_GTD', 'V') IS NOT NULL DROP VIEW dbo.vw_Source_GTD;
IF OBJECT_ID('data_warehouse.Fact_Terrorism_Incident', 'U') IS NOT NULL DROP TABLE data_warehouse.Fact_Terrorism_Incident;
IF OBJECT_ID('data_warehouse.Dim_Date', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Date;
IF OBJECT_ID('data_warehouse.Dim_Location', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Location;
IF OBJECT_ID('data_warehouse.Dim_Target', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Target;
IF OBJECT_ID('data_warehouse.Dim_Attack', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Attack;
IF OBJECT_ID('data_warehouse.Dim_Weapon', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Weapon;
IF OBJECT_ID('data_warehouse.Dim_Perpetrator', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Perpetrator;
IF OBJECT_ID('data_warehouse.Dim_Nationality', 'U') IS NOT NULL DROP TABLE data_warehouse.Dim_Nationality;
IF OBJECT_ID('staging.gtd_raw', 'U') IS NOT NULL DROP TABLE staging.gtd_raw;
IF OBJECT_ID('dbo.Data_Flow_Meta', 'U') IS NOT NULL DROP TABLE dbo.Data_Flow_Meta;
IF OBJECT_ID('dbo.ETL_Metadata', 'U') IS NOT NULL DROP TABLE dbo.ETL_Metadata;
GO

-- BẢNG QUẢN TRỊ METADATA CHO INCREMENTAL LOAD (LSET / CET)
CREATE TABLE dbo.Data_Flow_Meta (
    TableName VARCHAR(100) NULL,
    PackageName VARCHAR(100) NULL,
    LSET DATETIME NULL,
    CET DATETIME NULL
);

INSERT INTO dbo.Data_Flow_Meta (TableName, PackageName, LSET, CET)
VALUES ('GTD_Data', 'GTD_ETL', '1970-01-01', GETDATE());

CREATE TABLE dbo.ETL_Metadata (
    PackageName VARCHAR(100) NULL,
    LSET DATETIME NULL,
    CET DATETIME NULL
);

INSERT INTO dbo.ETL_Metadata (PackageName, LSET, CET)
VALUES ('GTD_FULL_DDS_ETL', '1970-01-01', '1970-01-01'); -- CET = 1970 => lan chay dau: CET = hien tai; dat CET = moc cat (qua khu) de nap full den moc do
GO

-- BẢNG TẦNG STAGING (staging.gtd_raw)
CREATE TABLE staging.gtd_raw (
    eventid BIGINT NULL, -- Cho phép NULL để Rule R01 bắt được dòng rác
    iyear INT NULL,
    imonth INT NULL,
    iday INT NULL,
    approxdate NVARCHAR(255) NULL,
    extended INT NULL,
    resolution NVARCHAR(255) NULL,
    country INT NULL,
    country_txt NVARCHAR(255) NULL,
    region INT NULL,
    region_txt NVARCHAR(255) NULL,
    provstate NVARCHAR(255) NULL,
    city NVARCHAR(255) NULL,
    latitude FLOAT NULL,
    longitude FLOAT NULL,
    specificity INT NULL,
    vicinity INT NULL,
    location NVARCHAR(MAX) NULL,
    summary NVARCHAR(MAX) NULL,
    crit1 INT NULL,
    crit2 INT NULL,
    crit3 INT NULL,
    doubtterr INT NULL,
    alternative INT NULL,
    alternative_txt NVARCHAR(255) NULL,
    multiple INT NULL,
    success INT NULL,
    suicide INT NULL,
    attacktype1 INT NULL,
    attacktype1_txt NVARCHAR(255) NULL,
    attacktype2 INT NULL,
    attacktype2_txt NVARCHAR(255) NULL,
    attacktype3 INT NULL,
    attacktype3_txt NVARCHAR(255) NULL,
    targtype1 INT NULL,
    targtype1_txt NVARCHAR(255) NULL,
    targsubtype1 INT NULL,
    targsubtype1_txt NVARCHAR(255) NULL,
    corp1 NVARCHAR(255) NULL,
    target1 NVARCHAR(255) NULL,
    natlty1 INT NULL,
    natlty1_txt NVARCHAR(255) NULL,
    targtype2 INT NULL,
    targtype2_txt NVARCHAR(255) NULL,
    targsubtype2 INT NULL,
    targsubtype2_txt NVARCHAR(255) NULL,
    corp2 NVARCHAR(255) NULL,
    target2 NVARCHAR(255) NULL,
    natlty2 INT NULL,
    natlty2_txt NVARCHAR(255) NULL,
    targtype3 INT NULL,
    targtype3_txt NVARCHAR(255) NULL,
    targsubtype3 INT NULL,
    targsubtype3_txt NVARCHAR(255) NULL,
    corp3 NVARCHAR(255) NULL,
    target3 NVARCHAR(255) NULL,
    natlty3 INT NULL,
    natlty3_txt NVARCHAR(255) NULL,
    gname NVARCHAR(255) NULL,
    gsubname NVARCHAR(255) NULL,
    gname2 NVARCHAR(255) NULL,
    gsubname2 NVARCHAR(255) NULL,
    gname3 NVARCHAR(255) NULL,
    gsubname3 NVARCHAR(255) NULL,
    motive NVARCHAR(MAX) NULL,
    guncertain1 INT NULL,
    guncertain2 INT NULL,
    guncertain3 INT NULL,
    individual INT NULL,
    nperps FLOAT NULL,
    nperpcap FLOAT NULL,
    claimed INT NULL,
    claimmode INT NULL,
    claimmode_txt NVARCHAR(255) NULL,
    claim2 INT NULL,
    claimmode2 INT NULL,
    claimmode2_txt NVARCHAR(255) NULL,
    claim3 INT NULL,
    claimmode3 INT NULL,
    claimmode3_txt NVARCHAR(255) NULL,
    compclaim INT NULL,
    weaptype1 INT NULL,
    weaptype1_txt NVARCHAR(255) NULL,
    weapsubtype1 INT NULL,
    weapsubtype1_txt NVARCHAR(255) NULL,
    weaptype2 INT NULL,
    weaptype2_txt NVARCHAR(255) NULL,
    weapsubtype2 INT NULL,
    weapsubtype2_txt NVARCHAR(255) NULL,
    weaptype3 INT NULL,
    weaptype3_txt NVARCHAR(255) NULL,
    weapsubtype3 INT NULL,
    weapsubtype3_txt NVARCHAR(255) NULL,
    weaptype4 INT NULL,
    weaptype4_txt NVARCHAR(255) NULL,
    weapsubtype4 INT NULL,
    weapsubtype4_txt NVARCHAR(255) NULL,
    weapdetail NVARCHAR(MAX) NULL,
    nkill FLOAT NULL,
    nkillus FLOAT NULL,
    nkillter FLOAT NULL,
    nwound FLOAT NULL,
    nwoundus FLOAT NULL,
    nwoundte FLOAT NULL,
    property INT NULL,
    propextent INT NULL,
    propextent_txt NVARCHAR(255) NULL,
    propvalue FLOAT NULL,
    propcomment NVARCHAR(MAX) NULL,
    ishostkid INT NULL,
    nhostkid FLOAT NULL,
    nhostkidus FLOAT NULL,
    nhours FLOAT NULL,
    ndays FLOAT NULL,
    kidhijcountry NVARCHAR(255) NULL,
    ransom INT NULL,
    ransomamt FLOAT NULL,
    ransomamtus FLOAT NULL,
    ransompaid FLOAT NULL,
    ransompaidus FLOAT NULL,
    ransomnote NVARCHAR(MAX) NULL,
    hostkidoutcome INT NULL,
    hostkidoutcome_txt NVARCHAR(255) NULL,
    nreleased FLOAT NULL,
    addnotes NVARCHAR(MAX) NULL,
    scite1 NVARCHAR(MAX) NULL,
    scite2 NVARCHAR(MAX) NULL,
    scite3 NVARCHAR(MAX) NULL,
    dbsource NVARCHAR(255) NULL,
    INT_LOG INT NULL,
    INT_IDEO INT NULL,
    INT_MISC INT NULL,
    INT_ANY INT NULL,
    related NVARCHAR(255) NULL,
    divert NVARCHAR(255) NULL,
    LastModifiedDate DATETIME NULL DEFAULT GETDATE() -- lay tu cot LastModifiedDate cua nguon; 'NA'/trong => NULL => view vw_* dung GETDATE()
);
GO

-- Chỉ mục tối ưu tốc độ truy vấn và JOIN trên bảng Staging
CREATE NONCLUSTERED INDEX IX_gtd_raw_eventid ON staging.gtd_raw (eventid);
CREATE NONCLUSTERED INDEX IX_gtd_raw_LastModifiedDate ON staging.gtd_raw (LastModifiedDate);
GO

-- VIEW NGUỒN CHO CÁC LUỒNG DATA FLOW TRONG SSIS (dbo.vw_Source_GTD)
CREATE VIEW dbo.vw_Source_GTD
AS
SELECT 
    eventid,
    ISNULL(iyear, 0) AS iyear,
    ISNULL(imonth, 0) AS imonth,
    ISNULL(iday, 0) AS iday,
    ISNULL(extended, 0) AS extended,
    ISNULL(country, -1) AS country,
    ISNULL(country_txt, N'Unknown') AS country_txt,
    ISNULL(region, -1) AS region,
    ISNULL(region_txt, N'Unknown') AS region_txt,
    ISNULL(provstate, N'Unknown') AS provstate,
    ISNULL(city, N'Unknown') AS city,
    latitude,
    longitude,
    ISNULL(vicinity, -9) AS vicinity,
    ISNULL(crit1, 0) AS crit1,
    ISNULL(crit2, 0) AS crit2,
    ISNULL(crit3, 0) AS crit3,
    ISNULL(doubtterr, -9) AS doubtterr,
    ISNULL(multiple, 0) AS multiple,
    ISNULL(success, 0) AS success,
    ISNULL(suicide, 0) AS suicide,
    ISNULL(attacktype1, 9) AS attacktype1,
    ISNULL(attacktype1_txt, N'Unknown') AS attacktype1_txt,
    ISNULL(targtype1, 20) AS targtype1,
    ISNULL(targtype1_txt, N'Unknown') AS targtype1_txt,
    ISNULL(targsubtype1, -1) AS targsubtype1,
    ISNULL(targsubtype1_txt, N'Unknown') AS targsubtype1_txt,
    ISNULL(corp1, N'Unknown') AS corp1,
    ISNULL(target1, N'Unknown') AS target1,
    ISNULL(natlty1, -1) AS natlty1,
    ISNULL(natlty1_txt, N'Unknown') AS natlty1_txt,
    ISNULL(gname, N'Unknown') AS gname,
    ISNULL(motive, N'Unknown') AS motive,
    ISNULL(guncertain1, 0) AS guncertain1,
    ISNULL(individual, 0) AS individual,
    ISNULL(nperps, 0) AS nperps,
    ISNULL(nperpcap, 0) AS nperpcap,
    ISNULL(claimed, -9) AS claimed,
    ISNULL(weaptype1, 13) AS weaptype1,
    ISNULL(weaptype1_txt, N'Unknown') AS weaptype1_txt,
    ISNULL(weapsubtype1, -1) AS weapsubtype1,
    ISNULL(weapsubtype1_txt, N'Unknown') AS weapsubtype1_txt,
    CASE WHEN ISNULL(nkill, 0) < 0 THEN 0 ELSE ISNULL(nkill, 0) END AS nkill,
    CASE WHEN ISNULL(nkillter, 0) < 0 THEN 0 ELSE ISNULL(nkillter, 0) END AS nkillter,
    CASE WHEN ISNULL(nwound, 0) < 0 THEN 0 ELSE ISNULL(nwound, 0) END AS nwound,
    CASE WHEN ISNULL(nwoundte, 0) < 0 THEN 0 ELSE ISNULL(nwoundte, 0) END AS nwoundte,
    ISNULL(property, -9) AS property,
    ISNULL(propextent, 4) AS propextent,
    ISNULL(propextent_txt, N'Unknown') AS propextent_txt,
    CASE WHEN ISNULL(propvalue, 0) < 0 THEN 0 ELSE ISNULL(propvalue, 0) END AS propvalue,
    ISNULL(ishostkid, 0) AS ishostkid,
    CASE WHEN ISNULL(nhostkid, 0) < 0 THEN 0 ELSE ISNULL(nhostkid, 0) END AS nhostkid,
    ISNULL(INT_LOG, -9) AS INT_LOG,
    ISNULL(INT_IDEO, -9) AS INT_IDEO,
    ISNULL(INT_MISC, -9) AS INT_MISC,
    ISNULL(INT_ANY, -9) AS INT_ANY,
    ISNULL(LastModifiedDate, GETDATE()) AS LastModifiedDate
FROM staging.gtd_raw;
GO

-- Bảng Dim_Date
CREATE TABLE data_warehouse.Dim_Date (
    DateKey INT NOT NULL PRIMARY KEY,
    [Year] INT NULL,
    Decade VARCHAR(10) NULL,
    [Quarter] NVARCHAR(10) NULL,
    [Month] INT NULL,
    [Day] INT NULL,
    TourismSeason NVARCHAR(20) NULL
);
GO

-- Bảng Dim_Location
CREATE TABLE data_warehouse.Dim_Location (
    LocationKey INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    RegionID INT NULL,
    RegionName NVARCHAR(255) NULL,
    CountryID INT NULL,
    CountryName NVARCHAR(255) NULL,
    ProvState NVARCHAR(255) NULL,
    City NVARCHAR(255) NULL,
    Latitude FLOAT NULL,
    Longitude FLOAT NULL,
    VicinityType NVARCHAR(50) NULL,
    EffectiveDate DATETIME NULL DEFAULT GETDATE(),
    EndDate DATETIME NULL,
    IsCurrent BIT NULL DEFAULT 1
);
GO

-- Bảng Dim_Target
CREATE TABLE data_warehouse.Dim_Target (
    TargetKey INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    TargetTypeID INT NULL,
    TargetTypeName NVARCHAR(255) NULL,
    TargetSubTypeID INT NULL,
    TargetSubTypeName NVARCHAR(255) NULL,
    TourismSector NVARCHAR(100) NULL,
    EffectiveDate DATETIME NULL DEFAULT GETDATE(),
    EndDate DATETIME NULL,
    IsCurrent BIT NULL DEFAULT 1
);
GO

-- Bảng Dim_Attack
CREATE TABLE data_warehouse.Dim_Attack (
    AttackKey INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    AttackTypeID INT NULL,
    AttackTypeName NVARCHAR(255) NULL,
    SecurityRisk NVARCHAR(100) NULL
);
GO

-- Bảng Dim_Weapon
CREATE TABLE data_warehouse.Dim_Weapon (
    WeaponKey INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    WeaponTypeID INT NULL,
    WeaponTypeName NVARCHAR(255) NULL,
    WeaponSubTypeID INT NULL,
    WeaponSubTypeName NVARCHAR(255) NULL
);
GO

-- Bảng Dim_Perpetrator
CREATE TABLE data_warehouse.Dim_Perpetrator (
    PerpetratorKey INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    GroupName NVARCHAR(255) NULL,
    IsIdentifiedGroup NVARCHAR(100) NULL,
    ClaimedStatus NVARCHAR(50) NULL
);
GO

-- Bảng Dim_Nationality
CREATE TABLE data_warehouse.Dim_Nationality (
    NationalityKey INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    NationalityID INT NULL,
    NationalityName NVARCHAR(255) NULL
);
GO

-- KHỞI TẠO BẢNG SỰ KIỆN (FACT TABLE) TRONG SCHEMA data_warehouse
CREATE TABLE data_warehouse.Fact_Terrorism_Incident (
    EventID BIGINT NOT NULL PRIMARY KEY,
    DateKey INT NOT NULL,
    LocationKey INT NOT NULL,
    TargetKey INT NOT NULL,
    WeaponKey INT NOT NULL,
    NationalityKey INT NOT NULL,
    AttackKey INT NOT NULL,
    PerpetratorKey INT NOT NULL,
    IncidentCount INT NULL DEFAULT 1,
    TotalKilled INT NULL DEFAULT 0,
    TotalWounded INT NULL DEFAULT 0,
    TotalCasualties INT NULL DEFAULT 0,
    VictimCasualties INT NULL DEFAULT 0,
    TotalHostages INT NULL DEFAULT 0,
    PropertyValueUSD NUMERIC(18, 2) NULL DEFAULT 0,
    IsSuccess BIT NULL DEFAULT 0,
    IsSuicide BIT NULL DEFAULT 0,
    IsExtended BIT NULL DEFAULT 0,
    IsPropertyDamaged BIT NULL DEFAULT 0,
    IsInternational BIT NULL DEFAULT 0,
    IsForeignTarget BIT NULL DEFAULT 0,
    IsHostageKidnapping BIT NULL DEFAULT 0,
    ModifiedDate DATETIME NOT NULL DEFAULT GETDATE(),
    CONSTRAINT FK_Fact_Date FOREIGN KEY (DateKey) REFERENCES data_warehouse.Dim_Date(DateKey),
    CONSTRAINT FK_Fact_Location FOREIGN KEY (LocationKey) REFERENCES data_warehouse.Dim_Location(LocationKey),
    CONSTRAINT FK_Fact_Target FOREIGN KEY (TargetKey) REFERENCES data_warehouse.Dim_Target(TargetKey),
    CONSTRAINT FK_Fact_Weapon FOREIGN KEY (WeaponKey) REFERENCES data_warehouse.Dim_Weapon(WeaponKey),
    CONSTRAINT FK_Fact_Nationality FOREIGN KEY (NationalityKey) REFERENCES data_warehouse.Dim_Nationality(NationalityKey),
    CONSTRAINT FK_Fact_Attack FOREIGN KEY (AttackKey) REFERENCES data_warehouse.Dim_Attack(AttackKey),
    CONSTRAINT FK_Fact_Perpetrator FOREIGN KEY (PerpetratorKey) REFERENCES data_warehouse.Dim_Perpetrator(PerpetratorKey)
);
GO

-- BẢNG NHẬT KÝ THỰC THI SSIS (dbo.ETL_Execution_Log)
IF OBJECT_ID('dbo.ETL_Execution_Log', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ETL_Execution_Log (
        LogID INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ETL_Execution_Log PRIMARY KEY,
        PackageName NVARCHAR(255) NOT NULL,
        ExecutionStartTime DATETIME NOT NULL,
        ExecutionEndTime DATETIME NULL,
        DurationSeconds INT NULL,
        RowsExtracted INT NOT NULL CONSTRAINT DF_Log_RowsExtracted DEFAULT 0,
        RowsFactInserted INT NOT NULL CONSTRAINT DF_Log_RowsFactInserted DEFAULT 0,
        RowsFactUpdated INT NOT NULL CONSTRAINT DF_Log_RowsFactUpdated DEFAULT 0,
        RowsFactDeleted INT NOT NULL CONSTRAINT DF_Log_RowsFactDeleted DEFAULT 0,
        RowsRejected INT NULL CONSTRAINT DF_Log_RowsRejected DEFAULT 0,
        Status NVARCHAR(20) NOT NULL,
        FailedTaskName NVARCHAR(255) NULL,
        ErrorMessage NVARCHAR(MAX) NULL
    );
END
GO
