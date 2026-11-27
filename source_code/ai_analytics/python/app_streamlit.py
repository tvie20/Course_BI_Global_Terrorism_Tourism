import json
import streamlit as st
from config import Settings
from db_connector import DatabaseConnector
from llm_client import GeminiClient
from pipeline_runner import run_batch_insights
from prompt_templates import build_qa_explanation_prompt, build_text_to_sql_prompt

st.set_page_config(page_title="GTD BI - Gemini AI Analytics", layout="wide")


@st.cache_resource
def init_services() -> tuple[DatabaseConnector, GeminiClient]:
    settings = Settings.from_env()
    return DatabaseConnector(settings), GeminiClient(settings)


def render_structured_insight(raw_content: str) -> None:
    try:
        parsed = json.loads(raw_content)
        for key, value in parsed.items():
            st.subheader(key.replace("_", " ").title())
            if isinstance(value, (list, dict)):
                st.json(value)
            else:
                st.write(value)
    except json.JSONDecodeError:
        st.write(raw_content)


def main() -> None:
    st.title("GTD Tourism & Aviation BI - AI-Assisted Analytics")
    db, llm = init_services()

    tab_summary, tab_qa = st.tabs(["AI Summary & Trend Analysis", "Natural Language Q&A"])

    with tab_summary:
        col_btn, col_info = st.columns([1, 4])
        with col_btn:
            if st.button("Refresh AI Insights", type="primary"):
                with st.spinner("Extracting DW metrics and calling Gemini API..."):
                    ids = run_batch_insights()
                st.success(f"Generated insights: {ids}")

        records = db.fetch_latest_insights(limit=6)
        if not records:
            st.info("No AI insights found in database. Click 'Refresh AI Insights' to generate.")
        else:
            for rec in records:
                header = f"[{rec['InsightType']}] {rec['FilterContext']} | {rec['GeneratedAt']} | {rec['ModelName']} ({rec['LatencyMs']} ms)"
                with st.expander(header, expanded=(rec == records[0])):
                    render_structured_insight(rec["GeneratedContent"])
                    with st.popover("Verify Source Metrics JSON"):
                        st.json(json.loads(rec["SourceMetricsJSON"]))

    with tab_qa:
        st.markdown("Ask any analytical question about the GTD Data Warehouse in English or Vietnamese.")
        user_question = st.text_input(
            "Analytical Question",
            placeholder="Example: Top 5 countries with the highest tourism incidents between 2010 and 2017?",
        )
        if st.button("Analyze", type="primary") and user_question.strip():
            try:
                with st.spinner("Generating read-only SQL via Gemini..."):
                    sys_sql, usr_sql = build_text_to_sql_prompt(user_question)
                    raw_sql, sql_ms = llm.generate_text(sys_sql, usr_sql, temperature=0.0)

                with st.spinner("Validating and querying GTD_Tourism_DW..."):
                    validated_sql, df = db.execute_safe_select(raw_sql)

                st.subheader("Generated & Validated SQL")
                st.code(validated_sql, language="sql")

                st.subheader(f"Verified Query Results ({len(df)} rows)")
                st.dataframe(df, use_container_width=True)

                with st.spinner("Generating grounded explanation..."):
                    preview_records = df.head(50).to_dict(orient="records")
                    sys_exp, usr_exp = build_qa_explanation_prompt(
                        user_question, validated_sql, preview_records
                    )
                    explanation, exp_ms = llm.generate_text(sys_exp, usr_exp, temperature=0.1)

                st.subheader("AI Explanation")
                st.write(explanation)
                st.caption(f"Model: {llm.model_name} | SQL Gen: {sql_ms} ms | Explanation: {exp_ms} ms")
            except Exception as exc:
                st.error(f"Query execution failed: {exc}")


if __name__ == "__main__":
    main()