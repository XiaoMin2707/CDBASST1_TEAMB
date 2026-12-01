-- Yap Jia Xuan S10272963E T03 ---


-- ==================================================
-- View: Member Rental History
-- Purpose: Allow members to view their own past rentals
-- ==================================================
CREATE OR ALTER VIEW vwMemberRentalHistory
AS
    SELECT
        R.rent_id AS RentalID,
        R.rent_memberid AS MemberID,
        R.rent_start_date AS StartDate,
        R.rent_return_date AS ReturnDate,
        R.rent_duration AS RentalDuration,
        B.bike_brand AS BikeBrand,
        B.bike_model AS BikeModel,
        S.stat_address AS StationAddress,
        S.stat_zone AS StationZone,
        R.rent_total_cost AS TotalCost

    FROM BikeRental R

    INNER JOIN Motorbike B
        ON R.rent_bikeid = B.bike_id

    INNER JOIN BikeStation S
        ON B.bike_station = S.stat_id

    -- Display only the current member's past rentals
    WHERE R.rent_memberid = USER_NAME()
        AND R.rent_return_date <= GETDATE()
GO

-- ==================================================
-- Security Permissions
-- ==================================================

-- Create database users for testing
IF USER_ID('M00002') IS NULL
    CREATE USER M00002 WITHOUT LOGIN

IF USER_ID('M00005') IS NULL
    CREATE USER M00005 WITHOUT LOGIN
GO

-- Allow members to access the View
GRANT SELECT ON dbo.vwMemberRentalHistory TO M00002
GRANT SELECT ON dbo.vwMemberRentalHistory TO M00005
GO

-- Prevent members from accessing the original tables
DENY SELECT ON dbo.Member TO M00002, M00005
DENY SELECT ON dbo.BikeRental TO M00002, M00005
DENY SELECT ON dbo.Motorbike TO M00002, M00005
DENY SELECT ON dbo.BikeStation TO M00002, M00005
DENY SELECT ON dbo.BikeCategory TO M00002, M00005
GO

-- ==================================================
-- Testing for View: Member Rental History
-- ==================================================

-- Test 1: Member M00002 views own rental history
-- Expected result: 2 rental records

EXECUTE AS USER = 'M00002'

SELECT * FROM dbo.vwMemberRentalHistory

REVERT
GO


-- Test 2: Member M00005 views own rental history
-- Expected result: 2 rental records

EXECUTE AS USER = 'M00005'

SELECT * FROM dbo.vwMemberRentalHistory

REVERT
GO


-- Test 3: Attempt to view another member's rental history
-- Expected result: No records returned

EXECUTE AS USER = 'M00002'

SELECT * FROM dbo.vwMemberRentalHistory
WHERE MemberID = 'M00005'

REVERT
GO


-- Test 4: Attempt to access BikeRental table directly
-- Expected result: Permission denied

EXECUTE AS USER = 'M00002'

SELECT * FROM dbo.BikeRental
GO

REVERT
GO


-- Test 5: Attempt to access Member table directly
-- Expected result: Permission denied

EXECUTE AS USER = 'M00002'

SELECT * FROM dbo.Member
GO

REVERT
GO
