USE [Beneq_v2]
GO
/****** Object:  StoredProcedure [Hmi].[GetRuntimeTraceFromToWithInitValue]    Script Date: 1/22/2026 10:28:00 AM ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

-- =============================================
-- Author:		Julian PEYR
-- Create date: 03.05.2023
-- Description:	Get Runtime trace data from given start time, end time and schema
-- =============================================
ALTER PROCEDURE [Hmi].[GetRuntimeTraceFromToWithInitValue] 	
    @fromTime nvarchar(23) = '',
    @toTime nvarchar(23) = '',
    @iSchema bigint =0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @maxTime nvarchar(23);
    DECLARE @minTime nvarchar(23);	
    DECLARE @lastId bigint;
    DECLARE @lastTime nvarchar(23);   

	SET @minTime=0;
	SET @maxTime=0;

    SELECT TOP 1 @minTime = [TIME] FROM RUNTIME_TraceQuery WHERE ID= -2 AND RUNTIME_ID=-2;
	SELECT TOP 1 @maxTime = [TIME] FROM RUNTIME_TraceQuery WHERE ID= -1 AND RUNTIME_ID=-2;	

    IF(@fromTime<@minTime OR @toTime>@maxTime )

        BEGIN
            DELETE FROM RUNTIME_TraceQuery

           INSERT INTO RUNTIME_TraceQuery VALUES(-2,-2,-1,-1,0,0,@fromTime,0)
           INSERT INTO RUNTIME_TraceQuery VALUES(-1,-2,-1,-1,0,0,@toTime,0)

            SELECT @lastId=[RUNTIME_ID], @lastTime=[TIME] FROM RUNTIME_TraceLS

            INSERT INTO RUNTIME_TraceQuery	
                    SELECT RUNTIME_Trace.*  FROM
                        RUNTIME_Trace
                        INNER JOIN
                        (
                            SELECT * FROM (SELECT [IDHEADER] , MIN([TIME]) AS minTime, IIF([IDHEADER]=@lastId, @lastTime,MAX([TIME]) ) AS maxTime FROM RUNTIME_Header GROUP BY [IDHEADER]) AS RHF
                            WHERE	RHF.[maxTime]>= @fromTime
                                    AND RHF.[minTime]<= @toTime
                        ) AS RH
                        ON RUNTIME_Trace.[RUNTIME_ID] = RH.[IDHEADER]
        END

    SELECT * FROM (
                    SELECT 	RUNTIME_TraceQuery.[ID],RUNTIME_TraceQuery.[RUNTIME_ID],RUNTIME_TraceQuery.[GROUP],
                            RUNTIME_TraceQuery.[COMPONENT],RUNTIME_TraceQuery.[FEEDBACK],RUNTIME_TraceQuery.[SETPOINT],
                             @fromTime as [TIME],RUNTIME_TraceQuery.[SQLTIME]
                    FROM RUNTIME_TraceQuery
                    INNER JOIN (
                                    SELECT [GROUP],[COMPONENT], MAX([TIME]) as [TIME] FROM RUNTIME_TraceQuery
                                    WHERE [TIME]<= @fromTime
                                    GROUP BY [GROUP], [COMPONENT]									
                                ) AS [rLastValue]
                    ON RUNTIME_TraceQuery.[COMPONENT] = [rLastValue].COMPONENT AND  RUNTIME_TraceQuery.[GROUP] = [rLastValue].[GROUP] AND  RUNTIME_TraceQuery.[TIME] = [rLastValue].[TIME]
                    UNION
                    SELECT RUNTIME_TraceQuery.* FROM RUNTIME_TraceQuery
                    WHERE [TIME]> @fromTime AND [TIME]<=@toTime
                ) AS r
    INNER JOIN(
                SELECT pkGroupId as [GROUP],pkComponentId as [COMPONENT]
                FROM RUNTIME_SchemaComponent
                WHERE pkSchemaId =@iSchema
                UNION 
				SELECT 0 as [GROUP], 0 as [COMPONENT]
                ) AS [rComponents]
    ON r.COMPONENT = [rComponents].[COMPONENT] AND r.[GROUP] = [rComponents].[GROUP]
    ORDER BY r.[TIME] ASC ;

END
