from typing import Any
from dashboard_metrics import (
    extract_all_dashboard_metrics,
    extract_dashboard_1_metrics,
    extract_dashboard_2_metrics,
    extract_dashboard_3_metrics,
)
from db_connector import DatabaseConnector


class GTDDataExtractor:
    def __init__(self, db: DatabaseConnector) -> None:
        self._db = db

    def extract_full_dashboard_payload(self) -> dict[str, Any]:
        with self._db.get_connection() as conn:
            return extract_all_dashboard_metrics(conn)

    def extract_kpi_payload(self) -> dict[str, Any]:
        with self._db.get_connection() as conn:
            d1 = extract_dashboard_1_metrics(conn)
            d2 = extract_dashboard_2_metrics(conn)
            d3 = extract_dashboard_3_metrics(conn)

            kpis = d1.get("overall_kpis", {})
            t_kpis = d2.get("threat_kpis", {})
            dis_kpis = d3.get("disruption_kpis", {})

            merged_kpis = {
                **kpis,
                "tourism_incidents": kpis.get("tourism_aviation_incidents", 0),
                "lethality_rate": kpis.get("avg_killed_per_incident", 0.0),
                "total_hostages": dis_kpis.get("total_hostages", 0.0),
                "suicide_rate_pct": t_kpis.get("suicide_rate_pct", 0.0),
                "hostage_rate_pct": dis_kpis.get("hostage_hijacking_rate_pct", 0.0),
                "extended_rate_pct": dis_kpis.get("extended_rate_pct", 0.0),
                "property_damage_rate_pct": t_kpis.get("property_damage_rate_pct", 0.0),
                "property_damage_usd": t_kpis.get("property_damage_usd", 0.0),
                "international_rate_pct": dis_kpis.get("international_rate_pct", 0.0),
            }

            return {
                "overall_kpis": merged_kpis,
                "by_tourism_sector": d1.get("by_tourism_sector", []),
                "by_target_detail": d2.get("by_target", []),
                "by_tourism_season": d1.get("by_tourism_season", []),
                "by_region": d1.get("by_region", []),
                "top_tourism_hotspots": d1.get("top_10_countries", []),
                "top_10_cities": d1.get("top_10_cities", []),
                "by_attack_method": d2.get("by_attack_risk", []),
                "by_weapon": d2.get("by_weapon", []),
                "by_claimed_status": d2.get("by_claimed_status", []),
                "top_10_perpetrators": d2.get("top_10_perpetrators", []),
                "by_vicinity": d3.get("by_vicinity", []),
                "top_10_extended_countries": d3.get("top_10_extended_countries", []),
                "top_15_nationalities": d3.get("top_15_nationalities", []),
            }

    def extract_trend_payload(self) -> dict[str, Any]:
        with self._db.get_connection() as conn:
            d1 = extract_dashboard_1_metrics(conn)
            d3 = extract_dashboard_3_metrics(conn)
            cursor = conn.cursor()

            cursor.execute("""
                SELECT
                    d.Decade AS decade,
                    SUM(CAST(f.IncidentCount AS BIGINT)) AS total_incidents,
                    SUM(CASE WHEN t.TourismSector <> N'Non-Tourism Baseline' THEN CAST(f.IncidentCount AS BIGINT) ELSE 0 END) AS tourism_incidents,
                    ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS total_casualties,
                    ROUND(SUM(ISNULL(f.TotalHostages, 0)), 2) AS total_hostages
                FROM data_warehouse.Fact_Terrorism_Incident f
                INNER JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
                INNER JOIN data_warehouse.Dim_Target t ON f.TargetKey = t.TargetKey
                GROUP BY d.Decade
                ORDER BY d.Decade
            """)
            by_decade = [
                {
                    "decade": row.decade,
                    "total_incidents": int(row.total_incidents or 0),
                    "tourism_incidents": int(row.tourism_incidents or 0),
                    "total_casualties": float(row.total_casualties or 0.0),
                    "total_hostages": float(row.total_hostages or 0.0),
                }
                for row in cursor.fetchall()
            ]

            cursor.execute("""
                SELECT TOP 10
                    d.Year AS year,
                    l.CountryName AS country,
                    p.GroupName AS group_name,
                    SUM(CAST(f.IncidentCount AS BIGINT)) AS incidents,
                    ROUND(SUM(ISNULL(f.TotalCasualties, 0)), 2) AS casualties
                FROM data_warehouse.Fact_Terrorism_Incident f
                INNER JOIN data_warehouse.Dim_Date d ON f.DateKey = d.DateKey
                INNER JOIN data_warehouse.Dim_Location l ON f.LocationKey = l.LocationKey
                INNER JOIN data_warehouse.Dim_Perpetrator p ON f.PerpetratorKey = p.PerpetratorKey
                WHERE d.Year BETWEEN 2012 AND 2017
                GROUP BY d.Year, l.CountryName, p.GroupName
                ORDER BY incidents DESC
            """)
            peak_drivers = [
                {
                    "year": int(row.year),
                    "country": row.country,
                    "group_name": row.group_name,
                    "incidents": int(row.incidents or 0),
                    "casualties": float(row.casualties or 0.0),
                }
                for row in cursor.fetchall()
            ]

            yearly_all = d1.get("yearly_trend_yoy", [])
            recent_yoy = [item for item in yearly_all if (item.get("year") or 0) >= 2008]

            return {
                "by_decade": by_decade,
                "yearly_trend_yoy_all": yearly_all,
                "recent_decade_yoy_2008_2017": recent_yoy,
                "peak_period_drivers_2012_2017": peak_drivers,
                "hostages_by_decade": d3.get("hostages_by_decade", []),
            }