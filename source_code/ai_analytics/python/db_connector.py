import re
from typing import Any
import pandas as pd
import pyodbc
from config import Settings

FORBIDDEN_SQL_PATTERN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|DROP|ALTER|TRUNCATE|EXEC|EXECUTE|MERGE|CREATE|GRANT|REVOKE|INTO|XP_|SP_)\b",
    re.IGNORECASE,
)


class DatabaseConnector:
    def __init__(self, settings: Settings) -> None:
        self._conn_str = (
            f"DRIVER={{{settings.db_driver}}};"
            f"SERVER={settings.db_server};"
            f"DATABASE={settings.db_name};"
            "Trusted_Connection=yes;"
        )

    def get_connection(self) -> pyodbc.Connection:
        return pyodbc.connect(self._conn_str, timeout=30)

    @staticmethod
    def sanitize_and_validate_sql(raw_sql: str) -> str:
        cleaned = re.sub(r"^```(?:sql)?\s*|\s*```$", "", raw_sql.strip(), flags=re.IGNORECASE).strip()
        cleaned = cleaned.rstrip(";").strip()
        if not cleaned:
            raise ValueError("Generated SQL query is empty.")
        if ";" in cleaned or "--" in cleaned or "/*" in cleaned:
            raise ValueError("Multi-statement queries or SQL comments are not allowed.")
        upper_sql = cleaned.upper()
        if not (upper_sql.startswith("SELECT") or upper_sql.startswith("WITH")):
            raise ValueError("Only read-only SELECT or CTE queries are permitted.")
        if FORBIDDEN_SQL_PATTERN.search(cleaned):
            raise ValueError("Query contains forbidden write or administrative SQL keywords.")
        return cleaned

    def execute_safe_select(self, raw_sql: str, max_rows: int = 200) -> tuple[str, pd.DataFrame]:
        validated_sql = self.sanitize_and_validate_sql(raw_sql)
        with self.get_connection() as conn:
            cursor = conn.cursor()
            cursor.execute(validated_sql)
            columns = [desc[0] for desc in cursor.description]
            rows = cursor.fetchmany(max_rows)
            df = pd.DataFrame.from_records(rows, columns=columns)
        return validated_sql, df

    def save_insight(
        self,
        model_name: str,
        insight_type: str,
        filter_context: str,
        source_metrics_json: str,
        generated_content: str,
        latency_ms: int,
    ) -> int:
        query = """
            SET NOCOUNT ON;
            INSERT INTO data_warehouse.AI_Analytics_Insights (
                ModelName,
                InsightType,
                FilterContext,
                SourceMetricsJSON,
                GeneratedContent,
                LatencyMs
            )
            VALUES (?, ?, ?, ?, ?, ?);
            SELECT CAST(SCOPE_IDENTITY() AS INT);
        """
        with self.get_connection() as conn:
            cursor = conn.cursor()
            cursor.execute(
                query,
                model_name,
                insight_type,
                filter_context,
                source_metrics_json,
                generated_content,
                latency_ms,
            )
            row = cursor.fetchone()
            conn.commit()
            return int(row[0])

    def fetch_latest_insights(self, limit: int = 10) -> list[dict[str, Any]]:
        query = f"""
            SELECT TOP ({int(limit)})
                InsightID,
                GeneratedAt,
                ModelName,
                InsightType,
                FilterContext,
                SourceMetricsJSON,
                GeneratedContent,
                LatencyMs
            FROM data_warehouse.AI_Analytics_Insights
            ORDER BY GeneratedAt DESC, InsightID DESC
        """
        with self.get_connection() as conn:
            cursor = conn.cursor()
            cursor.execute(query)
            columns = [desc[0] for desc in cursor.description]
            return [dict(zip(columns, row)) for row in cursor.fetchall()]