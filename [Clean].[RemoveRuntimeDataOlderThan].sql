USE [Beneq_v2]
GO
/****** Object:  StoredProcedure [Clean].[RemoveRuntimeDataOlderThan]    Script Date: 1/22/2026 10:23:26 AM ******/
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
-- =============================================
ALTER PROCEDURE [Clean].[RemoveRuntimeDataOlderThan]  

    @Days int = 3650

AS
BEGIN
   
    SET NOCOUNT ON; 

    DELETE  
    FROM RUNTIME_Trace 
        WHERE Runtime_Trace.RUNTIME_ID IN 
            (SELECT Runtime_Header.IDHEADER FROM RUNTIME_Header WHERE TIME < DATEADD(DAY, DATEDIFF(DAY, 0, GETDATE()), -@Days));
    
    DELETE  
    FROM RUNTIME_Data 
        WHERE RUNTIME_Data.RUNTIME_ID IN 
            (SELECT Runtime_Header.IDHEADER FROM RUNTIME_Header WHERE TIME < DATEADD(DAY, DATEDIFF(DAY, 0, GETDATE()), -@Days));

    DELETE  FROM RUNTIME_Header WHERE TIME < DATEADD(DAY, DATEDIFF(DAY, 0, GETDATE()), -@Days);

END
