import os
from dataclasses import dataclass
from dotenv import load_dotenv

load_dotenv()

SCHEMA_CONTEXT = """
Database: GTD_Tourism_DW (Microsoft SQL Server, schema: data_warehouse)

Tables and Columns:
1. data_warehouse.Fact_Terrorism_Incident (
   EventID BIGINT, DateKey INT, LocationKey INT, TargetKey INT,
   WeaponKey INT, NationalityKey INT, AttackKey INT, PerpetratorKey INT,
   IncidentCount INT, TotalKilled INT, TotalWounded INT,
   TotalCasualties INT (= TotalKilled + TotalWounded), VictimCasualties INT (không tính thủ phạm),
   TotalHostages INT, PropertyValueUSD NUMERIC (USD),
   IsSuccess BIT, IsSuicide BIT, IsExtended BIT, IsPropertyDamaged BIT,
   IsInternational BIT, IsForeignTarget BIT, IsHostageKidnapping BIT
)
2. data_warehouse.Dim_Date (
   DateKey INT, Year INT, Decade VARCHAR, Quarter NVARCHAR,
   Month INT, Day INT, TourismSeason NVARCHAR
)
3. data_warehouse.Dim_Location (
   LocationKey INT, RegionID INT, RegionName NVARCHAR, CountryID INT,
   CountryName NVARCHAR, ProvState NVARCHAR, City NVARCHAR,
   Latitude FLOAT, Longitude FLOAT, VicinityType NVARCHAR,
   EffectiveDate DATETIME, EndDate DATETIME, IsCurrent BIT
)
4. data_warehouse.Dim_Target (
   TargetKey INT, TargetTypeID INT, TargetTypeName NVARCHAR,
   TargetSubTypeID INT, TargetSubTypeName NVARCHAR, TourismSector NVARCHAR,
   EffectiveDate DATETIME, EndDate DATETIME, IsCurrent BIT
)
5. data_warehouse.Dim_Attack (
   AttackKey INT, AttackTypeID INT, AttackTypeName NVARCHAR, SecurityRisk NVARCHAR
)
6. data_warehouse.Dim_Weapon (
   WeaponKey INT, WeaponTypeID INT, WeaponTypeName NVARCHAR,
   WeaponSubTypeID INT, WeaponSubTypeName NVARCHAR
)
7. data_warehouse.Dim_Perpetrator (
   PerpetratorKey INT, GroupName NVARCHAR,
   IsIdentifiedGroup NVARCHAR, ClaimedStatus NVARCHAR
)
8. data_warehouse.Dim_Nationality (
   NationalityKey INT, NationalityID INT, NationalityName NVARCHAR
)
9. dbo.bad_data (dòng dữ liệu bị loại khỏi ETL)
   (BadDataID BIGINT, RunID UNIQUEIDENTIFIER, LogID INT, RuleCode VARCHAR, RuleName NVARCHAR, EventID BIGINT,
   IYear INT, CountryTxt NVARCHAR, GName NVARCHAR, RejectReason NVARCHAR, RawRowJSON NVARCHAR, RejectedAt DATETIME)
10. dbo.ETL_DQ_Result (kết quả từng rule mỗi lần chạy)
   (ResultID BIGINT, RunID UNIQUEIDENTIFIER, LogID INT, RuleCode VARCHAR, RuleName NVARCHAR, Action VARCHAR,
   RowsChecked INT, RowsFailed INT, Outcome NVARCHAR, ErrorMessage NVARCHAR, ExecutedAt DATETIME)
11. dbo.KPI_Definition (định nghĩa KPI có phiên bản; EffectiveTo IS NULL = đang dùng)
   (KPIID INT, KPICode VARCHAR, Version INT, KPIName NVARCHAR, Expression NVARCHAR, FilterCondition NVARCHAR,
   Unit NVARCHAR, Description NVARCHAR, ChangeNote NVARCHAR, EffectiveFrom DATETIME, EffectiveTo DATETIME, IsActive BIT)
12. dbo.KPI_Result (giá trị KPI theo từng phiên bản định nghĩa)
   (ResultID BIGINT, KPICode VARCHAR, Version INT, KPIValue DECIMAL, YearFrom INT, YearTo INT, CalculatedAt DATETIME)

Rules:
- Use T-SQL syntax (TOP N instead of LIMIT).
- Always cast BIT columns to INT before SUM (e.g., SUM(CAST(f.IsSuccess AS INT))).
- Dim_Location và Dim_Target có cột IsCurrent (lịch sử SCD); khi chỉ cần bản hiện hành thì lọc IsCurrent = 1.
- Tourism & Aviation incidents exclude TourismSector = N'Non-Tourism Baseline'.
"""


@dataclass(frozen=True)
class Settings:
    db_server: str
    db_name: str
    db_driver: str
    gemini_api_key: str
    gemini_model: str

    @classmethod
    def from_env(cls) -> "Settings":
        api_key = os.getenv("GEMINI_API_KEY", "").strip()
        if not api_key:
            raise ValueError("GEMINI_API_KEY is missing in environment variables.")
        return cls(
            db_server=os.getenv("GTD_DB_SERVER", "localhost").strip(),
            db_name=os.getenv("GTD_DB_NAME", "GTD_Tourism_DW").strip(),
            db_driver=os.getenv("GTD_DB_DRIVER", "ODBC Driver 17 for SQL Server").strip(),
            gemini_api_key=api_key,
            gemini_model=os.getenv("GEMINI_MODEL", "gemini-3.1-flash-lite").strip(),
        )