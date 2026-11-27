import json
from config import Settings
from data_extractor import GTDDataExtractor
from db_connector import DatabaseConnector
from llm_client import GeminiClient
from prompt_templates import build_summary_prompt, build_trend_prompt


def run_batch_insights() -> dict[str, int]:
    settings = Settings.from_env()
    db = DatabaseConnector(settings)
    extractor = GTDDataExtractor(db)
    llm = GeminiClient(settings)

    kpi_payload = extractor.extract_kpi_payload()
    sys_sum, usr_sum = build_summary_prompt(kpi_payload)
    summary_json, sum_latency = llm.generate_json(sys_sum, usr_sum)
    summary_id = db.save_insight(
        model_name=llm.model_name,
        insight_type="EXECUTIVE_SUMMARY",
        filter_context="Global 1970-2017 KPI Snapshot",
        source_metrics_json=json.dumps(kpi_payload, ensure_ascii=False),
        generated_content=json.dumps(summary_json, ensure_ascii=False),
        latency_ms=sum_latency,
    )

    trend_payload = extractor.extract_trend_payload()
    sys_trd, usr_trd = build_trend_prompt(trend_payload)
    trend_json, trd_latency = llm.generate_json(sys_trd, usr_trd)
    trend_id = db.save_insight(
        model_name=llm.model_name,
        insight_type="TREND_EXPLANATION",
        filter_context="Decade & 2008-2017 YoY Variance",
        source_metrics_json=json.dumps(trend_payload, ensure_ascii=False),
        generated_content=json.dumps(trend_json, ensure_ascii=False),
        latency_ms=trd_latency,
    )

    return {"summary_insight_id": summary_id, "trend_insight_id": trend_id}


if __name__ == "__main__":
    result = run_batch_insights()
    print(f"Insights saved successfully: {result}")