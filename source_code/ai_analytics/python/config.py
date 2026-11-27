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
   IncidentCount INT, TotalKilled FLOAT, TotalWounded FLOAT,
   TotalCasualties FLOAT, VictimCasualties FLOAT, TotalHostages FLOAT,
   PropertyValueUSD FLOAT,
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
   Latitude NUMERIC, Longitude NUMERIC, VicinityType NVARCHAR
)
4. data_warehouse.Dim_Target (
   TargetKey INT, TargetTypeID INT, TargetTypeName NVARCHAR,
   TargetSubTypeID INT, TargetSubTypeName NVARCHAR, TourismSector NVARCHAR,
   ValidFrom DATETIME, ValidTo DATETIME, IsCurrent BIT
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

Rules:
- Use T-SQL syntax (TOP N instead of LIMIT).
- Always cast BIT columns to INT before SUM (e.g., SUM(CAST(f.IsSuccess AS INT))).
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