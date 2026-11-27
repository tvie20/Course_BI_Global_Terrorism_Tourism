USE [GTD_Tourism_DW];
GO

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
        Status NVARCHAR(20) NOT NULL,
        FailedTaskName NVARCHAR(255) NULL,
        ErrorMessage NVARCHAR(MAX) NULL
    );
END
GO