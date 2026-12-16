from decimal import Decimal
from typing import Any


NON_TOURISM_SECTOR = "Non-Tourism Baseline"


def _serialize_value(value: Any) -> Any:
    if isinstance(value, Decimal):
        return float(value)
    return value


def _fetch_all(conn: Any, sql: str) -> list[dict[str, Any]]:
    cursor = conn.cursor()
    cursor.execute(sql)
    columns = [desc[0] for desc in cursor.description]
    rows = cursor.fetchall()
    return [
        {col: _serialize_value(val) for col, val in zip(columns, row)}
        for row in rows
    ]


def _fetch_one(conn: Any, sql: str) -> dict[str, Any]:
    rows = _fetch_all(conn, sql)
    return rows[0] if rows else {}


def extract_dashboard_1_metrics(conn: Any) -> dict[str, Any]:
    kpi_sql = f"""
    SELECT
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_aviation_incidents,
        ROUND(
            100.0 * SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS FLOAT) ELSE 0 END)
            / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0),
            2
        ) AS tourism_share_pct,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)), 2) AS total_killed,
        ROUND(SUM(ISNULL(f.TotalWounded, 0)), 2) AS total_wounded,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(
            SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0),
            2
        ) AS avg_killed_per_incident,
        ROUND(
            100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0),
            2
        ) AS success_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    """

    seasonality_sql = f"""
    SELECT
        d.TourismSeason AS tourism_season,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_aviation_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    GROUP BY d.TourismSeason
    ORDER BY tourism_aviation_incidents DESC
    """

    by_region_sql = f"""
    SELECT
        l.RegionName AS region_name,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_aviation_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS avg_killed_per_incident,
        ROUND(100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS success_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    GROUP BY l.RegionName
    ORDER BY total_incidents DESC
    """

    by_sector_sql = """
    SELECT
        t.TourismSector AS tourism_sector,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)), 2) AS total_killed,
        ROUND(SUM(ISNULL(f.TotalWounded, 0)), 2) AS total_wounded,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS success_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    GROUP BY t.TourismSector
    ORDER BY total_incidents DESC
    """

    top_countries_sql = f"""
    SELECT TOP 10
        l.CountryName AS country_name,
        l.RegionName AS region_name,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_aviation_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    GROUP BY l.CountryName, l.RegionName
    ORDER BY tourism_aviation_incidents DESC
    """

    top_cities_sql = f"""
    SELECT TOP 10
        l.City AS city,
        l.CountryName AS country_name,
        SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_aviation_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    WHERE l.City IS NOT NULL AND l.City <> 'Unknown'
    GROUP BY l.City, l.CountryName
    ORDER BY tourism_aviation_incidents DESC
    """

    yearly_trend_sql = f"""
    WITH YearlyBase AS (
        SELECT
            d.Year AS year,
            SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
            SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_aviation_incidents,
            ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties
        FROM data_warehouse.Fact_Terrorism_Incident f
        JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
        JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
        GROUP BY d.Year
    )
    SELECT
        year,
        total_incidents,
        tourism_aviation_incidents,
        total_casualties,
        ROUND(100.0 * tourism_aviation_incidents / NULLIF(CAST(total_incidents AS FLOAT), 0), 2) AS tourism_share_pct,
        ROUND(
            100.0 * (total_incidents - LAG(total_incidents) OVER (ORDER BY year))
            / NULLIF(CAST(LAG(total_incidents) OVER (ORDER BY year) AS FLOAT), 0),
            2
        ) AS incident_growth_yoy_pct
    FROM YearlyBase
    ORDER BY year ASC
    """

    return {
        "overall_kpis": _fetch_one(conn, kpi_sql),
        "by_tourism_sector": _fetch_all(conn, by_sector_sql),
        "by_tourism_season": _fetch_all(conn, seasonality_sql),
        "by_region": _fetch_all(conn, by_region_sql),
        "top_10_countries": _fetch_all(conn, top_countries_sql),
        "top_10_cities": _fetch_all(conn, top_cities_sql),
        "yearly_trend_yoy": _fetch_all(conn, yearly_trend_sql),
    }


def extract_dashboard_2_metrics(conn: Any) -> dict[str, Any]:
    kpi_sql = """
    SELECT
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS avg_killed_per_incident,
        ROUND(100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS success_rate_pct,
        ROUND(100.0 * SUM(CAST(f.IsPropertyDamaged AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS property_damage_rate_pct,
        ROUND(SUM(ISNULL(f.PropertyValueUSD, 0)), 2) AS property_damage_usd,
        ROUND(100.0 * SUM(CAST(f.IsSuicide AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS suicide_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    """

    by_target_sql = """
    SELECT TOP 15
        t.TourismSector AS tourism_sector,
        t.TargetTypeName AS target_type,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(100.0 * SUM(CAST(f.IsPropertyDamaged AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS property_damage_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    GROUP BY t.TourismSector, t.TargetTypeName
    ORDER BY total_incidents DESC
    """

    by_weapon_sql = """
    SELECT
        w.WeaponTypeName AS weapon_type,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS avg_killed_per_incident,
        ROUND(SUM(ISNULL(f.PropertyValueUSD, 0)), 2) AS property_damage_usd
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Weapon w ON f.WeaponKey = w.WeaponKey
    GROUP BY w.WeaponTypeName
    ORDER BY total_incidents DESC
    """

    by_attack_risk_sql = """
    SELECT
        a.SecurityRisk AS security_risk,
        a.AttackTypeName AS attack_type,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(100.0 * SUM(CAST(f.IsSuccess AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS success_rate_pct,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS avg_killed_per_incident
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Attack a ON f.AttackKey = a.AttackKey
    GROUP BY a.SecurityRisk, a.AttackTypeName
    ORDER BY total_incidents DESC
    """

    by_claimed_status_sql = """
    SELECT
        p.ClaimedStatus AS claimed_status,
        p.IsIdentifiedGroup AS is_identified_group,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(100.0 * SUM(CAST(f.IsSuicide AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS suicide_rate_pct,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS avg_killed_per_incident
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Perpetrator p ON f.PerpetratorKey = p.PerpetratorKey
    GROUP BY p.ClaimedStatus, p.IsIdentifiedGroup
    ORDER BY total_incidents DESC
    """

    top_perpetrators_sql = """
    SELECT TOP 10
        p.GroupName AS group_name,
        p.ClaimedStatus AS claimed_status,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(100.0 * SUM(CAST(f.IsSuicide AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS suicide_rate_pct,
        ROUND(SUM(ISNULL(f.TotalKilled, 0)) / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0), 2) AS avg_killed_per_incident
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Perpetrator p ON f.PerpetratorKey = p.PerpetratorKey
    WHERE p.GroupName IS NOT NULL AND p.GroupName <> 'Unknown'
    GROUP BY p.GroupName, p.ClaimedStatus
    ORDER BY total_incidents DESC
    """

    return {
        "threat_kpis": _fetch_one(conn, kpi_sql),
        "by_target": _fetch_all(conn, by_target_sql),
        "by_weapon": _fetch_all(conn, by_weapon_sql),
        "by_attack_risk": _fetch_all(conn, by_attack_risk_sql),
        "by_claimed_status": _fetch_all(conn, by_claimed_status_sql),
        "top_10_perpetrators": _fetch_all(conn, top_perpetrators_sql),
    }


def extract_dashboard_3_metrics(conn: Any) -> dict[str, Any]:
    kpi_sql = f"""
    SELECT
        ROUND(SUM(ISNULL(f.TotalHostages, 0)), 2) AS total_hostages,
        ROUND(
            100.0 * SUM(CASE WHEN t.TourismSector <> '{NON_TOURISM_SECTOR}' THEN CAST(f.IncidentCount AS FLOAT) ELSE 0 END)
            / NULLIF(SUM(CAST(f.IncidentCount AS FLOAT)), 0),
            2
        ) AS tourism_share_pct,
        ROUND(100.0 * SUM(CAST(f.IsInternational AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS international_rate_pct,
        ROUND(100.0 * SUM(CAST(f.IsExtended AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS extended_rate_pct,
        ROUND(100.0 * SUM(CASE WHEN f.IsHostageKidnapping = 1 OR a.AttackTypeName = 'Hijacking' THEN 1 ELSE 0 END) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS hostage_hijacking_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
    JOIN data_warehouse.Dim_Attack a ON f.AttackKey = a.AttackKey
    """

    by_vicinity_sql = """
    SELECT
        l.VicinityType AS vicinity_type,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(SUM(ISNULL(f.TotalHostages, 0)), 2) AS total_hostages
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
    GROUP BY l.VicinityType
    ORDER BY total_incidents DESC
    """

    hostages_by_decade_sql = """
    SELECT
        d.Decade AS decade,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalHostages, 0)), 2) AS total_hostages,
        ROUND(100.0 * SUM(CASE WHEN f.IsHostageKidnapping = 1 OR a.AttackTypeName = 'Hijacking' THEN 1 ELSE 0 END) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS hostage_hijacking_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
    JOIN data_warehouse.Dim_Attack a ON f.AttackKey = a.AttackKey
    GROUP BY d.Decade
    ORDER BY d.Decade ASC
    """

    top_extended_countries_sql = """
    SELECT TOP 10
        l.CountryName AS country_name,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalHostages, 0)), 2) AS total_hostages,
        ROUND(100.0 * SUM(CAST(f.IsExtended AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS extended_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
    GROUP BY l.CountryName
    HAVING SUM(CAST(f.IncidentCount AS BIGINT)) >= 50
    ORDER BY extended_rate_pct DESC
    """

    top_nationalities_sql = """
    SELECT TOP 15
        n.NationalityName AS nationality_name,
        SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
        ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
        ROUND(100.0 * SUM(CAST(f.IsInternational AS INT)) / NULLIF(CAST(COUNT(*) AS FLOAT), 0), 2) AS international_rate_pct
    FROM data_warehouse.Fact_Terrorism_Incident f
    JOIN data_warehouse.Dim_Nationality n ON f.NationalityKey = n.NationalityKey
    GROUP BY n.NationalityName
    ORDER BY total_incidents DESC
    """

    return {
        "disruption_kpis": _fetch_one(conn, kpi_sql),
        "by_vicinity": _fetch_all(conn, by_vicinity_sql),
        "hostages_by_decade": _fetch_all(conn, hostages_by_decade_sql),
        "top_10_extended_countries": _fetch_all(conn, top_extended_countries_sql),
        "top_15_nationalities": _fetch_all(conn, top_nationalities_sql),
    }


def extract_all_dashboard_metrics(conn: Any) -> dict[str, Any]:
    return {
        "dashboard_1_overview": extract_dashboard_1_metrics(conn),
        "dashboard_2_threat_weapon": extract_dashboard_2_metrics(conn),
        "dashboard_3_disruption_hotspots": extract_dashboard_3_metrics(conn),
    }