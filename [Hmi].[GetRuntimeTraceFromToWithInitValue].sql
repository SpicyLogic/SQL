USE [Beneq_v2]
GO
/****** Object:  StoredProcedure [Hmi].[RequestRuntimeTraceFromToWithInitValue]    Script Date: 2026/1/22 11:07:44 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

-- =============================================
-- Author:		Julian PEYR
-- Create date: 18.08.2023
-- Description:	Request historical data for a given start time, end time
-- =============================================
ALTER PROCEDURE [Hmi].[RequestRuntimeTraceFromToWithInitValue] 	
    @fromTime nvarchar(23) = '',
    @toTime nvarchar(23) = '',
	@forceCancelled bit=0

AS
BEGIN
    SET NOCOUNT ON;

	DECLARE @countR int;
	DECLARE @LastIdTable table (id bigint)
	DECLARE @dialog_handle UNIQUEIDENTIFIER;	
	DECLARE @XMLMessage XML
	DECLARE @result int;
	DECLARE @needToForce bit=0;

	BEGIN TRANSACTION;  
  
	EXEC @result = sp_getapplock @Resource = 'TraceFromToLock',  @LockMode = 'Exclusive', @LockTimeout=1000; 
	IF @result IN ( 0, 1 )
	BEGIN

		--Clean old requests (more than 2 days)
		DELETE FROM RUNTIME_TraceQueryQueue WHERE [rTime]<DATEADD(day,-2,SYSDATETIME())

		IF(@forceCancelled=0 )
		BEGIN

			SELECT @countR = COUNT(id) FROM RUNTIME_TraceQueryQueue WHERE [executed] = 0 AND [running] = 0 AND [cancelled] = 0
   
			IF(@countR>0)
			BEGIN
				SELECT [id], CONVERT(nvarchar(23), [rTime], 121) AS [TIME], 1 AS [Reason] FROM RUNTIME_TraceQueryQueue WHERE [executed] = 0 AND [running] = 0 AND [cancelled] = 0
				SET @needToForce=1
			END
			IF( @needToForce=0)
			BEGIN
				SELECT @countR = COUNT(id) FROM RUNTIME_TraceQueryQueue WHERE ([executed] = 0 AND [running] = 1) OR ([executed] = 1 AND  [resultRead] = 0) AND [cancelled] = 0

				IF(@countR>0)
				BEGIN
					SELECT [id], CONVERT(nvarchar(23), [rTime], 121) AS [TIME], 2 AS [Reason] FROM RUNTIME_TraceQueryQueue WHERE ([executed] = 0 AND  [running] = 1) OR ([executed] = 1 AND  [resultRead] = 0) AND [cancelled] = 0
					SET @needToForce=1
				END
			END
		END
		ELSE
			UPDATE RUNTIME_TraceQueryQueue SET [cancelled]= 1 WHERE  (([executed] = 0 AND [running] = 0) OR ([executed] = 0 AND  [running] = 1) OR ([executed] = 1 AND [resultRead] = 0));
		
		IF(@needToForce=0)
		BEGIN
			INSERT INTO RUNTIME_TraceQueryQueue(executed,running,cancelled,rTime,resultDeleted,resultRead,paramPFT,paramPTT,paramSchemaId,outputTable)
			OUTPUT inserted.id INTO @LastIdTable
			VALUES (0,0,0, SYSDATETIME(),0,0,@fromTime, @toTime,-1,'')

			--Create to be sent to the queue
			SELECT @XMLMessage = (
									SELECT *
									FROM @LastIdTable
									FOR XML PATH('')
									,TYPE
								)

			BEGIN DIALOG @dialog_handle  
			FROM SERVICE RuntimeTraceService 
			TO SERVICE 'RuntimeTraceService'
			ON CONTRACT [RuntimeTraceContract]
			WITH ENCRYPTION = OFF;
			--Send message to the queue
			SEND ON CONVERSATION @dialog_handle MESSAGE TYPE RuntimeTraceRequest(@XMLMessage);  

			SELECT id, '' AS [TIME], 0 AS [Reason] FROM @LastIdTable
		END

	END
	ELSE
		SELECT -1 as [id], '' AS [TIME], 3 AS [Reason]

	COMMIT TRANSACTION; 

END