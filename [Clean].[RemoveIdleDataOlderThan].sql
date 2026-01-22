USE [Beneq_v2]
GO
/****** Object:  StoredProcedure [Clean].[RemoveIdleDataOlderThan]    Script Date: 2026/1/22 11:07:21 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
-- =============================================
-- v1
-- Author:        OlliM
-- Create date: 20.3.2020
-- Description:    Removes idle data older than n days
-- ---------------------------------------------
-- v2
-- Updated by: Julian PEYR
-- Update Date: 01.08.2023
-- Update: Replace Runtime_Header.ID to Runtime_Header.IDHEADER
-- ---------------------------------------------
-- v3
-- Updated by: Julian PEYR
-- Update Date: 18.08.2023
-- Update: 
--     - Limit to 1000000 the number rows of IDLE data which will be deleted
-- ---------------------------------------------
-- v4
-- Updated by: Julian PEYR
-- Update Date: 16.07.2024
-- Update: 
--     - Add the possibility to force a data deletion
--     - Data can no longer be deleted if it locks
-- =============================================
ALTER PROCEDURE [Clean].[RemoveIdleDataOlderThan] 
   
    @Days int = 3650,
	@forceDelete smallint = 0,
	@forceDays int =  3650
	
AS
BEGIN

    SET NOCOUNT ON;
		
	DECLARE @IDHEADERs TABLE (IDHEADER INT);
	DECLARE @RemainingIDHEADERs TABLE (IDHEADER INT);
	DECLARE @DeletedIDHEADERs TABLE (IDHEADER INT);
	DECLARE @nbIDHeader2Delete INT;

	INSERT INTO @IDHEADERs
	SELECT IDHEADER FROM RUNTIME_Header WHERE (TIME < DATEADD(DAY, DATEDIFF(DAY, 0, GETDATE()), -@Days) AND RUNTIME_Header.TITLE = '' AND RUNTIME_Header.Lock = 0) OR [STATE]='OnDel';
	
	SELECT @nbIDHeader2Delete = COUNT(*) FROM @IDHEADERs;

	IF(@nbIDHeader2Delete = 0  AND @forceDelete = 1)
	BEGIN
		INSERT INTO @IDHEADERs
		SELECT TOP 1 IDHEADER FROM RUNTIME_Header WHERE TIME < DATEADD(DAY, DATEDIFF(DAY, 0, GETDATE()), -@forceDays) AND RUNTIME_Header.TITLE = '' AND RUNTIME_Header.Lock = 0  ORDER BY ID ASC;
	END
	
	DELETE TOP (1000000) FROM RUNTIME_Trace WHERE Runtime_Trace.RUNTIME_ID IN (SELECT IDHEADER FROM @IDHEADERs);

	INSERT INTO @RemainingIDHEADERs
	SELECT DISTINCT RUNTIME_ID FROM RUNTIME_Trace WHERE Runtime_Trace.RUNTIME_ID IN (SELECT IDHEADER FROM @IDHEADERs);

	INSERT INTO @DeletedIDHEADERs
	SELECT IDHEADER FROM @IDHEADERs WHERE IDHEADER NOT IN( SELECT IDHEADER FROM @RemainingIDHEADERs)							
						
	DELETE FROM RUNTIME_Data WHERE RUNTIME_Data.RUNTIME_ID IN ( SELECT IDHEADER FROM @DeletedIDHEADERs);
	DELETE FROM RUNTIME_Header WHERE IDHEADER IN (SELECT IDHEADER FROM @DeletedIDHEADERs);
				
	UPDATE RUNTIME_Header SET [STATE]='OnDel' WHERE IDHEADER IN (SELECT IDHEADER FROM @RemainingIDHEADERs);

	SELECT @nbIDHeader2Delete = COUNT(*) FROM @IDHEADERs;

	IF(@nbIDHeader2Delete = 0 ) -- If there is notthing to delete, take the opertunity to check if some recipe_content has to be deleted.
	BEGIN
		DELETE FROM RECIPE_Content WHERE RECIPE_ID NOT IN (SELECT DISTINCT [RecipeID] FROM ( 
							SELECT SETPOINT AS [RecipeID] FROM RUNTIME_Trace WHERE [GROUP] = 0
							UNION
							SELECT ID AS [RecipeID] FROM  RECIPE_Header
						) AS T1)	
	END
	   
	SELECT @nbIDHeader2Delete AS [HeaderOnDelete];

END