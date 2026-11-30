/***************************************************************************************************
MỤC ĐÍCH: 
    - Lập lịch tự động chạy gói SSIS Package.dtsx định kỳ (hoặc kích hoạt theo nhu cầu).
    - Tự động xóa Job cũ nếu đã tồn tại để tránh xung đột cấu hình.
    - Hỗ trợ đường dẫn 8.3 Short Name (NHM~1\SEMINAR\350DE~1.BON) giúp SQL Server Agent SSIS 
      Subsystem không bị lỗi khi đường dẫn chứa ký tự tiếng Việt có dấu ("Nhóm").
    - Tự động nhận diện tài khoản sở hữu Job (Job Owner) linh hoạt (sa hoặc tài khoản Windows hiện tại).

HƯỚNG DẪN SỬ DỤNG:
    1. Đảm bảo dịch vụ SQL Server Agent (MSSQLSERVER) đang ở trạng thái RUNNING.
    2. Mở tệp tin này trong SSMS và nhấn F5 (Execute).
    3. Trong Object Explorer của SSMS:
       -> Mở thư mục "SQL Server Agent" -> "Jobs".
       -> Chuột phải vào "JOB_GTD_Tourism_ETL_Incremental" -> chọn "Start Job at Step...".
***************************************************************************************************/

USE [msdb];
GO

------------------------------------------
PRINT N'BẮT ĐẦU TẠO SQL SERVER AGENT JOB: [JOB_GTD_Tourism_ETL_Incremental]...';

-- 1. Xóa Job cũ nếu đã tồn tại để làm mới cấu hình
IF EXISTS (SELECT job_id FROM msdb.dbo.sysjobs WHERE name = N'JOB_GTD_Tourism_ETL_Incremental')
BEGIN
    EXEC msdb.dbo.sp_delete_job @job_name = N'JOB_GTD_Tourism_ETL_Incremental', @delete_unused_schedule = 1;
    PRINT N'>> Đã xóa phiên bản Job cũ.';
END
GO

BEGIN TRANSACTION;
DECLARE @ReturnCode INT = 0;

-- 2. Đảm bảo Category [Uncategorized (Local)] tồn tại
IF NOT EXISTS (SELECT name FROM msdb.dbo.syscategories WHERE name = N'[Uncategorized (Local)]' AND category_class = 1)
BEGIN
    EXEC @ReturnCode = msdb.dbo.sp_add_category @class = N'JOB', @type = N'LOCAL', @name = N'[Uncategorized (Local)]';
    IF (@@ERROR <> 0 OR @ReturnCode <> 0) GOTO QuitWithRollback;
END

-- 3. Tạo Job mới với Owner linh hoạt
DECLARE @JobOwner sysname = SUSER_SNAME();
DECLARE @jobId BINARY(16);

EXEC @ReturnCode = msdb.dbo.sp_add_job 
    @job_name = N'JOB_GTD_Tourism_ETL_Incremental', 
    @enabled = 1, 
    @notify_level_eventlog = 0, 
    @notify_level_email = 0, 
    @notify_level_netsend = 0, 
    @notify_level_page = 0, 
    @delete_level = 0, 
    @description = N'Lập lịch chạy tự động gói SSIS Package.dtsx nạp tăng dần và áp dụng kiểm soát Data Quality vào GTD_Tourism_DW.', 
    @category_name = N'[Uncategorized (Local)]', 
    @owner_login_name = @JobOwner, 
    @job_id = @jobId OUTPUT;
IF (@@ERROR <> 0 OR @ReturnCode <> 0) GOTO QuitWithRollback;

-- 4. Thêm Job Step chạy gói SSIS Package.dtsx
-- LƯU Ý: Dùng đường dẫn 8.3 Short Name (NHM~1\SEMINAR\350DE~1.BON) để tránh lỗi Unicode tiếng Việt ("Nhóm") trong Agent Subsystem.
-- Nếu máy bạn chuyển thư mục khác, có thể đổi sang đường dẫn tương ứng:
-- /FILE "\"D:\US\BI\Nhóm\SEMINAR\3. Bonus\source_code\GTD_Tourism_ETL\Package.dtsx\""
EXEC @ReturnCode = msdb.dbo.sp_add_jobstep 
    @job_id = @jobId, 
    @step_name = N'Run_SSIS_GTD_Package', 
    @step_id = 1, 
    @cmdexec_success_code = 0, 
    @on_success_action = 1, 
    @on_success_step_id = 0, 
    @on_fail_action = 2, 
    @on_fail_step_id = 0, 
    @retry_attempts = 0, 
    @retry_interval = 0, 
    @os_run_priority = 0, 
    @subsystem = N'SSIS', 
    @command = N'/FILE "\"D:\US\BI\NHM~1\SEMINAR\350DE~1.BON\source_code\GTD_Tourism_ETL\Package.dtsx\"" /CHECKPOINTING OFF /REPORTING E', 
    @database_name = N'master', 
    @flags = 0;
IF (@@ERROR <> 0 OR @ReturnCode <> 0) GOTO QuitWithRollback;

EXEC @ReturnCode = msdb.dbo.sp_update_job @job_id = @jobId, @start_step_id = 1;
IF (@@ERROR <> 0 OR @ReturnCode <> 0) GOTO QuitWithRollback;

-- 5. Lập lịch định kỳ (Mỗi tuần 1 lần vào lúc 00:00:00)
EXEC @ReturnCode = msdb.dbo.sp_add_jobschedule 
    @job_id = @jobId, 
    @name = N'Weekly_ETL_Schedule', 
    @enabled = 1, 
    @freq_type = 8,                 -- Weekly
    @freq_interval = 1,             -- Sunday
    @freq_subday_type = 1,          -- At specified time
    @freq_subday_interval = 0, 
    @freq_relative_interval = 0, 
    @freq_recurrence_factor = 1, 
    @active_start_date = 20261120, 
    @active_end_date = 99991231, 
    @active_start_time = 0, 
    @active_end_time = 235959;
IF (@@ERROR <> 0 OR @ReturnCode <> 0) GOTO QuitWithRollback;

-- 6. Gán Job vào SQL Server cục bộ
EXEC @ReturnCode = msdb.dbo.sp_add_jobserver @job_id = @jobId, @server_name = N'(local)';
IF (@@ERROR <> 0 OR @ReturnCode <> 0) GOTO QuitWithRollback;

COMMIT TRANSACTION;
PRINT N'>> ĐÃ TẠO THÀNH CÔNG SQL SERVER AGENT JOB [JOB_GTD_Tourism_ETL_Incremental]!';
GOTO EndSave;

QuitWithRollback:
    IF (@@TRANCOUNT > 0) ROLLBACK TRANSACTION;
    PRINT N'>> LỖI: Không thể khởi tạo Job. Vui lòng kiểm tra quyền sysadmin và dịch vụ SQL Server Agent.';

EndSave:
GO
