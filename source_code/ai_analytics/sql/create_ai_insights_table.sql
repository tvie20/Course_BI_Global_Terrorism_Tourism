USE GTD_Tourism_DW;
GO

IF OBJECT_ID('data_warehouse.AI_Analytics_Insights', 'U') IS NULL
BEGIN
    CREATE TABLE data_warehouse.AI_Analytics_Insights (
        InsightID INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AI_Analytics_Insights PRIMARY KEY,
        GeneratedAt DATETIME NOT NULL CONSTRAINT DF_AI_Insights_GeneratedAt DEFAULT GETDATE(),
        ModelName NVARCHAR(100) NOT NULL,
        InsightType NVARCHAR(50) NOT NULL,
        FilterContext NVARCHAR(255) NOT NULL,
        SourceMetricsJSON NVARCHAR(MAX) NOT NULL,
        GeneratedContent NVARCHAR(MAX) NOT NULL,
        LatencyMs INT NOT NULL
    );
END
GO