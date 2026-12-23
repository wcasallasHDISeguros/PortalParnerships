USE [Liberty]
GO

/****** Object:  UserDefinedFunction [APOYO].[fn_StripCharacters]    Script Date: 12/23/2026 2:21:27 PM ******/
SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE FUNCTION [APOYO].[fn_StripCharacters]
(
       @String NVARCHAR(MAX), 
       @MatchExpression VARCHAR(255)
)
RETURNS NVARCHAR(MAX)
AS
BEGIN
       SET @MatchExpression =  '%['+@MatchExpression+']%'

       WHILE PatIndex(@MatchExpression, @String) > 0
           SET @String = Stuff(@String, PatIndex(@MatchExpression, @String), 1, '')

       RETURN @String

END
GO


 