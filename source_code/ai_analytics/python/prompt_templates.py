import json
from typing import Any
from config import SCHEMA_CONTEXT


# ---------------------------------------------------------------------------
# Quy tắc chung (dùng lại cho các prompt phân tích để đảm bảo nhất quán)
# ---------------------------------------------------------------------------
_COMMON_RULES = (
    "QUY TẮC BẮT BUỘC:\n"
    "1. Ngôn ngữ: viết toàn bộ nội dung bằng TIẾNG VIỆT, văn phong báo cáo quản trị BI, "
    "ngắn gọn, khách quan. Giữ nguyên tên quốc gia, tên tổ chức khủng bố và tên trường dữ liệu "
    "như trong JSON. Dùng dấu chấm làm phân cách hàng nghìn (ví dụ 181.691) và dấu phẩy "
    "cho phần thập phân (ví dụ 8,66%).\n"
    "2. Trích dẫn số liệu ngay trong câu: mỗi nhận định phải kèm con số CHÍNH XÁC lấy từ JSON "
    "và ghi nguồn trong ngoặc vuông ngay sau con số theo dạng [tên_nhóm_trong_JSON.tên_khóa]. "
    "Nếu số liệu thuộc một phần tử cụ thể của danh sách thì ghi thêm tên phần tử trong ngoặc tròn, ví dụ: "
    "'... chiếm 8,66% [overall_kpis.tourism_share_pct] ...', "
    "'... 1.553 vụ [top_tourism_hotspots(Iraq).tourism_aviation_incidents] ...'. "
    "Mỗi con số trong câu phải có nhãn riêng đặt ngay sau nó (một câu có hai con số thì có hai nhãn). "
    "Không làm tròn khác với JSON.\n"
    "3. Chống suy diễn: chỉ dùng dữ kiện có trong JSON. Tuyệt đối không thêm sự kiện lịch sử, "
    "nguyên nhân chính trị, mốc thời gian hay con số từ kiến thức bên ngoài. "
    "Không tự tính toán thêm những chỉ số không có trong JSON, trừ phép so sánh đơn giản "
    "(lớn hơn, nhỏ hơn, tăng, giảm) giữa các con số đã cho.\n"
    "4. Quy tắc từ chối: nếu JSON không có dữ liệu để kết luận một ý nào đó, viết đúng câu "
    "'Dữ liệu hiện có không đủ để kết luận về <nội dung>.' thay vì đoán.\n"
    "5. Phân biệt rõ 'quan sát' (có trong dữ liệu) với 'nhận định cần kiểm chứng' "
    "(suy luận hợp lý nhưng dữ liệu chưa chứng minh). Nhận định cần kiểm chứng phải bắt đầu "
    "bằng cụm 'Giả thuyết cần kiểm chứng:'.\n"
    "6. Đầu ra là MỘT đối tượng JSON hợp lệ duy nhất, không kèm markdown hay chú thích bên ngoài. "
    "Mỗi giá trị là một chuỗi văn bản; có thể dùng '\\n- ' để tạo gạch đầu dòng bên trong chuỗi.\n"
    "7. Khi trích một giá trị trung bình hoặc tỷ lệ của một nhóm, phải nêu kèm quy mô mẫu "
    "(số vụ của nhóm đó) nếu JSON có. Nếu nhóm chiếm dưới 1% tổng số vụ, phải ghi rõ "
    "'mẫu nhỏ, cần thận trọng khi diễn giải' thay vì kết luận mạnh.\n"
    "8. Một số nhãn trong JSON (tên loại vũ khí, loại tấn công...) có thể bị cắt cụt do giới hạn độ dài "
    "(ví dụ 'Vehicle (n'). Giữ nguyên nhãn như trong JSON, KHÔNG tự suy đoán hay dịch nghĩa đầy đủ "
    "của nhãn bị cắt.\n"
    "9. Không dùng các từ 'tương quan', 'nhân quả', 'dẫn đến', 'gây ra' để mô tả quan hệ giữa các chỉ số, "
    "vì JSON không chứa phép tính tương quan hay nhân quả. Chỉ dùng 'đồng thời với', 'trùng giai đoạn với', "
    "'đóng góp nhiều nhất'.\n"
    "10. Phạm vi số liệu: mỗi con số chỉ thuộc đúng phạm vi của bản ghi chứa nó. Trong bản ghi theo "
    "quốc gia/khu vực, các khóa total_incidents, total_casualties... là số của TOÀN BỘ các ngành, "
    "KHÔNG phải của riêng nhóm Du lịch - Hàng không; số của riêng nhóm này nằm ở các khóa có chữ "
    "'tourism' (ví dụ tourism_aviation_incidents). Tuyệt đối không ghép số thuộc hai phạm vi khác nhau "
    "vào cùng một câu (ví dụ không đặt số thương vong toàn quốc ngay sau số vụ du lịch của quốc gia đó). "
    "Khi cần, ghi rõ phạm vi: 'toàn bộ các ngành' hoặc 'riêng du lịch - hàng không'.\n"
    "11. Xếp hạng và cực trị: chỉ dùng 'cao nhất', 'thấp nhất', 'dẫn đầu' sau khi đã so sánh tất cả "
    "phần tử trong CÙNG một danh sách. Không đặt giá trị thuộc hai chiều phân tích khác nhau "
    "(ví dụ loại tấn công và loại vũ khí) vào cùng một nhận định xếp hạng.\n"
    "12. Bằng chứng phải cùng thời kỳ với nhận định: số liệu của năm nằm ngoài giai đoạn đang được giải thích "
    "không được dùng làm bằng chứng cho giai đoạn đó.\n"
    "13. Mọi tỷ lệ hoặc giá trị trung bình của một nhóm phải kèm số vụ của chính nhóm đó (xem quy tắc 7)."
)


def build_summary_prompt(kpi_payload: dict[str, Any]) -> tuple[str, str]:
    system_instruction = (
        "Bạn là chuyên viên phân tích BI về an ninh điểm đến du lịch và hạ tầng hàng không, "
        "viết báo cáo cho ban quản lý. Mọi nhận định phải dựa hoàn toàn trên các chỉ số "
        "đã tính sẵn trong JSON được cung cấp.\n\n"
        f"{_COMMON_RULES}"
    )
    user_prompt = (
        "Hãy viết bản tóm tắt điều hành (executive summary) từ bộ KPI của Global Terrorism Database bên dưới.\n\n"
        "Trả về đối tượng JSON có đúng 4 khóa sau:\n"
        "- 'overview': 2-3 câu nêu bức tranh tổng thể (tổng số vụ, thương vong, mức độ nghiêm trọng, tỷ lệ thành công).\n"
        "- 'sector_highlights': các điểm nổi bật của nhóm mục tiêu Du lịch và Hàng không "
        "(số vụ, tỷ trọng trên tổng số vụ, thương vong, mức độ nghiêm trọng so với toàn bộ). "
        "Nếu có số liệu theo ngành con hoặc khu vực thì nêu ngành/khu vực dẫn đầu.\n"
        "- 'risk_alerts': 2-4 cảnh báo rủi ro, mỗi cảnh báo là một gạch đầu dòng kèm con số làm căn cứ. "
        "Chỉ cảnh báo những gì có số liệu hỗ trợ.\n"
        "- 'recommendations': 2-3 khuyến nghị hành động cho đơn vị quản lý an ninh điểm đến/sân bay, "
        "mỗi khuyến nghị phải nêu rõ số liệu trong JSON làm cơ sở.\n\n"
        "Ví dụ về CÁCH TRÌNH BÀY (chỉ minh họa định dạng, các ký hiệu <...> là chỗ giữ chỗ, "
        "KHÔNG được sao chép vào kết quả, phải thay bằng số liệu thật trong JSON):\n"
        "{\"overview\": \"Cơ sở dữ liệu ghi nhận <số vụ> vụ [<nhóm_json>.<khóa>], gây <số thương vong> thương vong [<nhóm_json>.<khóa>] ...\", "
        "\"sector_highlights\": \"- Nhóm Du lịch - Hàng không chiếm <tỷ lệ>% [<nhóm_json>.<khóa>] ...\", "
        "\"risk_alerts\": \"- <Cảnh báo> (<số liệu> [<nhóm_json>.<khóa>])\", "
        "\"recommendations\": \"- <Khuyến nghị> dựa trên <số liệu> [<nhóm_json>.<khóa>]\"}\n\n"
        "DỮ LIỆU KPI (JSON):\n"
        f"{json.dumps(kpi_payload, ensure_ascii=False)}"
    )
    return system_instruction, user_prompt


def build_trend_prompt(trend_payload: dict[str, Any]) -> tuple[str, str]:
    system_instruction = (
        "Bạn là chuyên viên phân tích định lượng BI, chuyên giải thích biến động và bất thường "
        "của xu hướng theo thời gian. Chỉ giải thích các đợt tăng giảm dựa trên tỷ lệ % YoY "
        "và các bản ghi nhân tố đóng góp (quốc gia, tổ chức, loại tấn công...) có trong JSON.\n\n"
        f"{_COMMON_RULES}\n"
        "14. Khi nói về nguyên nhân, chỉ được nêu những nhân tố có trong các bản ghi 'driver' của JSON. "
        "Không gán nguyên nhân bên ngoài dữ liệu (chiến tranh, chính sách, sự kiện chính trị...). "
        "Dữ liệu chỉ cho thấy các yếu tố đóng góp, không chứng minh nguyên nhân: gọi là 'yếu tố đóng góp', "
        "không khẳng định là 'nguyên nhân'.\n"
        "15. Mỗi bản ghi nhân tố là MỘT TỔ HỢP (năm, quốc gia, nhóm - nếu JSON có các trường đó). Số vụ và số "
        "thương vong của bản ghi chỉ thuộc về tổ hợp đó, KHÔNG phải của cả quốc gia hay cả nhóm. Luôn gọi tên "
        "đủ các trường của tổ hợp (ví dụ: \"nhóm 'Unknown' tại Iraq năm 2014\"), không viết như thể số đó là "
        "của riêng quốc gia. Danh sách chỉ chứa các tổ hợp lớn nhất, nên không được kết luận quốc gia hoặc nhóm "
        "nào 'đóng góp nhiều nhất vào toàn bộ xu hướng'. Được phép đếm số phần tử trong danh sách "
        "(ví dụ: bao nhiêu trên tổng số bản ghi thuộc nhóm 'Unknown') và nêu rõ phép đếm đó. "
        "Nếu nhóm là 'Unknown' thì nói rõ đó là các vụ chưa xác định được tổ chức thực hiện.\n"
        "16. Giả thuyết: mỗi 'Giả thuyết cần kiểm chứng' phải dẫn ít nhất một số liệu cụ thể (kèm nhãn) làm "
        "căn cứ, tối đa một giả thuyết, và nêu loại dữ liệu cần thêm để kiểm chứng. Không dùng các cụm "
        "'liên quan mật thiết', 'gắn liền', 'có mối liên hệ chặt chẽ'."
    )
    user_prompt = (
        "Phân tích xu hướng của thập kỷ và các biến động YoY giai đoạn 2008-2017 trong JSON bên dưới, "
        "đồng thời giải thích các giai đoạn đỉnh dựa trên nhân tố đóng góp.\n\n"
        "Trả về đối tượng JSON có đúng 3 khóa sau:\n"
        "- 'trend_overview': 2-3 câu mô tả hình dạng xu hướng (giai đoạn tăng, đỉnh, giảm) "
        "kèm năm và con số tương ứng.\n"
        "- 'key_fluctuations': liệt kê dạng gạch đầu dòng các năm biến động mạnh nhất "
        "(cả tăng và giảm), mỗi dòng nêu năm, % YoY và giá trị tuyệt đối nếu JSON có.\n"
        "- 'root_cause_drivers': giải thích các yếu tố đóng góp vào đợt đỉnh/biến động: "
        "nêu các tổ hợp (nhóm, quốc gia, năm) có số vụ lớn nhất kèm số liệu (theo quy tắc 15). "
        "Phần nào chỉ là suy luận thì đặt sau cụm 'Giả thuyết cần kiểm chứng:'. "
        "Nếu JSON không có dữ liệu nhân tố, viết 'Dữ liệu hiện có không đủ để kết luận về nguyên nhân.'\n\n"
        "Ví dụ về CÁCH TRÌNH BÀY (chỉ minh họa định dạng, các ký hiệu <...> là chỗ giữ chỗ, "
        "KHÔNG được sao chép vào kết quả):\n"
        "{\"trend_overview\": \"Số vụ tăng từ <năm đầu> đến đỉnh <năm đỉnh> với <số vụ> vụ [<nhóm_json>.<khóa>] ...\", "
        "\"key_fluctuations\": \"- <Năm>: tăng <x>% YoY [<nhóm_json>.<khóa>] ...\", "
        "\"root_cause_drivers\": \"- Nhóm '<tên nhóm>' tại <quốc gia> năm <năm>: <y> vụ [<nhóm_json>.<khóa>] ...\"}\n\n"
        "DỮ LIỆU XU HƯỚNG (JSON):\n"
        f"{json.dumps(trend_payload, ensure_ascii=False)}"
    )
    return system_instruction, user_prompt


def build_text_to_sql_prompt(user_question: str) -> tuple[str, str]:
    system_instruction = (
        "Bạn là chuyên gia viết T-SQL cho SQL Server trên kho dữ liệu dạng Star Schema. "
        "Chỉ trả về DUY NHẤT một câu truy vấn SELECT (hoặc CTE bắt đầu bằng WITH) hợp lệ, "
        "chỉ đọc dữ liệu, không kèm markdown, không kèm giải thích. "
        "Tuyệt đối không dùng INSERT, UPDATE, DELETE, DROP, ALTER, TRUNCATE hay EXEC.\n"
        "Quy tắc bổ sung:\n"
        "- Dùng cú pháp T-SQL (TOP n thay cho LIMIT) và tên bảng đầy đủ kèm schema như trong mô tả.\n"
        "- Chỉ dùng bảng và cột có trong mô tả schema, không tự bịa tên cột.\n"
        "- Với câu hỏi dạng xếp hạng/liệt kê, luôn có TOP (tối đa 200) và ORDER BY phù hợp.\n"
        "- Nếu câu hỏi không thể trả lời bằng các bảng và cột đã cho, trả về đúng: "
        "SELECT 'OUT_OF_SCOPE' AS Message\n"
        "- Phạm vi mặc định: tính trên TOÀN BỘ dữ liệu, KHÔNG tự thêm điều kiện lọc ngành. "
        "Chỉ lọc theo nhóm Du lịch - Hàng không (TourismSector <> N'Non-Tourism Baseline') hoặc theo một "
        "ngành cụ thể khi câu hỏi nhắc rõ du lịch, hàng không, sân bay, khách sạn, giao thông vận tải "
        "hoặc tên ngành. Không thêm bất kỳ điều kiện WHERE nào mà câu hỏi không yêu cầu."
    )
    user_prompt = (
        f"{SCHEMA_CONTEXT}\n\n"
        "LÀM RÕ PHẠM VI (ưu tiên hơn mọi quy tắc nào ở trên về nhóm Du lịch - Hàng không): "
        "dòng 'Tourism & Aviation incidents exclude TourismSector = N'Non-Tourism Baseline'' chỉ là "
        "ĐỊNH NGHĨA của nhóm Du lịch - Hàng không, không phải bộ lọc mặc định. Bảng Fact chứa TẤT CẢ các vụ "
        "tấn công (cả nhóm 'Non-Tourism Baseline'). Chỉ dùng điều kiện TourismSector khi câu hỏi nhắc "
        "rõ du lịch, hàng không, sân bay, khách sạn, giao thông vận tải hoặc một ngành cụ thể.\n\n"
        f"Câu hỏi của người dùng: {user_question}\n\n"
        "Trước khi viết SQL, tự kiểm tra: câu hỏi trên có nhắc đến du lịch, hàng không hoặc một ngành "
        "cụ thể không? Nếu KHÔNG, tuyệt đối không dùng điều kiện TourismSector và không JOIN Dim_Target "
        "chỉ để lọc.\n\n"
        "Viết một câu truy vấn T-SQL SELECT tối ưu, trả lời chính xác câu hỏi chỉ dựa trên "
        "các bảng và cột ở trên."
    )
    return system_instruction, user_prompt


def build_qa_explanation_prompt(
    user_question: str,
    executed_sql: str,
    result_records: list[dict[str, Any]],
) -> tuple[str, str]:
    system_instruction = (
        "Bạn là trợ lý dữ liệu BI. Chỉ trả lời câu hỏi của người dùng dựa trên các dòng kết quả "
        "của câu SQL đã thực thi. Quy tắc:\n"
        "- Trả lời bằng đúng ngôn ngữ của câu hỏi (câu hỏi tiếng Việt thì trả lời tiếng Việt).\n"
        "- Nếu tập kết quả rỗng, nói rõ là không có dữ liệu phù hợp, không đoán.\n"
        "- Nếu kết quả là 'OUT_OF_SCOPE', nói rằng kho dữ liệu hiện không có thông tin để trả lời câu hỏi này.\n"
        "- Không thêm số liệu hay kiến thức bên ngoài kết quả; không suy diễn nguyên nhân.\n"
        "- Nếu số dòng kết quả đạt giới hạn 200, nhắc rằng kết quả có thể đã bị cắt bớt.\n"
        "- Đọc kỹ câu SQL và nêu rõ PHẠM VI của kết quả ngay ở đầu câu trả lời: các điều kiện WHERE đã áp dụng "
        "(ví dụ 'chỉ tính các vụ thuộc nhóm Du lịch - Hàng không', 'chỉ năm 2014') hoặc 'tính trên toàn bộ dữ liệu' "
        "nếu không có bộ lọc. Không để người đọc hiểu một kết quả đã lọc là kết quả toàn cầu."
    )
    user_prompt = (
        f"Câu hỏi: {user_question}\n\n"
        f"SQL đã thực thi:\n{executed_sql}\n\n"
        f"Các dòng kết quả (JSON, {len(result_records)} dòng):\n"
        f"{json.dumps(result_records, ensure_ascii=False, default=str)}\n\n"
        "Hãy viết phần giải thích ngắn gọn, có thể kiểm chứng: nêu kết luận chính trước, "
        "sau đó trích dẫn các con số chính xác từ kết quả (tên cột và giá trị)."
    )
    return system_instruction, user_prompt
