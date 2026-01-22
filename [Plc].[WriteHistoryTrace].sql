USE [Beneq_v2]
GO
/****** Object:  StoredProcedure [Plc].[WriteHistoryTrace]    Script Date: 1/22/2026 10:28:54 AM ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

-- =============================================
-- v1
-- Author:		OM
-- Create date: 20.8.2018
-- ---------------------------------------------
-- v2
-- Updated by: Julian PEYR
-- Update Date: 03.05.2023
-- Update: 
--		- Input data is now a json string
--		- Add internal @SQLTIME field (BIGINT)
--		- Check @RUNTIME_ID before INSERT
--		- Add insertion to Runtime_TraceLS table
--		- Add insertion to Runtime_TraceLiveMemory
-- ---------------------------------------------
-- Description:	WriteHistoryTrace
-- =============================================
ALTER PROCEDURE [Plc].[WriteHistoryTrace] 
    @JSON nvarchar(max) = ''	
AS
BEGIN

    SET NOCOUNT ON;
    DECLARE @SQLTIME bigint;
    DECLARE @TIME nvarchar(23)='';
	DECLARE @TIMEUPDATE nvarchar(23)='';
    DECLARE @RUNTIME_ID int=0;

    SET @SQLTIME = DATEDIFF_BIG(MILLISECOND,'2020-01-01 00:00:00.000', SYSUTCDATETIME());   
    
    /****** CREATE temporary table from JSON string ******/
    SELECT *,@SQLTIME as [SQLTIME]  INTO #tmpTraces FROM OPENJSON ( @JSON )  WITH (   
                                                [RUNTIME_ID] int '$[0]',  
                                                [GROUP]	smallint '$[1]',
                                                [COMPONENT]	smallint '$[2]',
                                                [FEEDBACK]   int '$[3]',
                                                [SETPOINT]   int '$[4]',
                                                [TIME]   nvarchar(23) '$[5]'	
                                            ) 
    
    /****** INSERT new values to the trace tables ******/
    INSERT INTO RUNTIME_Trace SELECT * FROM #tmpTraces WHERE  #tmpTraces.[GROUP] <> -1 AND #tmpTraces.[COMPONENT] <> -1 AND #tmpTraces.[RUNTIME_ID]>0;
    INSERT INTO RUNTIME_TraceLiveMemory SELECT * FROM #tmpTraces WHERE  #tmpTraces.[GROUP] <> -1 AND #tmpTraces.[COMPONENT] <> -1 AND #tmpTraces.[RUNTIME_ID]>0;
    
    /****** UPDATE the last component value ******/
    UPDATE RUNTIME_Component SET
                RUNTIME_Component.lastFBValue = #tmpTraces.[FEEDBACK],
                RUNTIME_Component.lastSPValue = #tmpTraces.[SETPOINT],
                RUNTIME_Component.lastTIME = #tmpTraces.[TIME],
                RUNTIME_Component.lastRuntimeId = #tmpTraces.[RUNTIME_ID],
                RUNTIME_Component.lastSQLTIME = @SQLTIME
                FROM
                RUNTIME_Component
                INNER JOIN
                #tmpTraces
                ON RUNTIME_Component.idGroup = #tmpTraces.[GROUP] AND RUNTIME_Component.idComponent = #tmpTraces.[COMPONENT]

    /****** Get the last Life sign time ******/
	SELECT TOP 1 @TIME= [TIME], @RUNTIME_ID=[RUNTIME_ID] FROM #tmpTraces WHERE [GROUP] = -1 AND [COMPONENT] = -1 AND [RUNTIME_ID]>0 ORDER BY [TIME] DESC;
	SET @TIMEUPDATE = CONVERT(nvarchar(23), DATEADD(MINUTE, -15,@TIME), 121);

    /****** DELETE too old data from RUNTIME_TraceMemory (>15 min) ******/
    DELETE RUNTIME_TraceLiveMemory FROM RUNTIME_TraceLiveMemory AS T1
    INNER JOIN (
        SELECT * FROM (
            SELECT [GROUP],[COMPONENT], COUNT([ID]) as elCpt, MAX([TIME]) as maxTime FROM RUNTIME_TraceLiveMemory WHERE [TIME]< @TIMEUPDATE GROUP BY [GROUP], [COMPONENT]
            ) AS T2
            WHERE T2.elCpt >= 2
        ) AS T3
        ON T1.[GROUP] = T3.[GROUP] AND T1.[COMPONENT] = T3.[COMPONENT] AND T1.[TIME]< T3.maxTime
	
	
    /****** UPDATE the time of the older elements (>15 min) ******/
	UPDATE RUNTIME_TraceLiveMemory SET RUNTIME_TraceLiveMemory.[TIME] = @TIMEUPDATE
	WHERE RUNTIME_TraceLiveMemory.TIME < @TIMEUPDATE
    
    /****** UPDATE trace life sign table ******/    
    IF(@RUNTIME_ID>0)
    BEGIN
        UPDATE RUNTIME_TraceLS SET [TIME] = @TIME, [SQLTIME]= @SQLTIME, [RUNTIME_ID]= @RUNTIME_ID ;		
    END

END
