-- Yap Jia Xuan S10272963E T03 ---


-- ==================================================
-- View: Member Rental History
-- Purpose: Allow members to view their own past rentals
-- ==================================================
CREATE OR ALTER VIEW dbo.vwMemberRentalHistory
AS
    SELECT
        R.rent_id AS RentalID,
        R.rent_memberid AS MemberID,
        R.rent_start_date AS StartDate,
        R.rent_return_date AS ReturnDate,
        R.rent_duration AS RentalDuration,
        B.bike_brand AS BikeBrand,
        B.bike_model AS BikeModel,
        C.cat_engine_cc AS BikeCategory,
        S.stat_address AS StationAddress,
        S.stat_zone AS StationZone,
        R.rent_extra_km AS ExtraKM,
        R.rent_total_cost AS TotalCost

    FROM BikeRental R

    INNER JOIN Motorbike B
        ON R.rent_bikeid = B.bike_id

    INNER JOIN BikeStation S
        ON B.bike_station = S.stat_id

    INNER JOIN BikeCategory C
        ON B.bike_category = C.cat_id

    -- Display only the current member's past rentals
    WHERE R.rent_memberid = USER_NAME()
        AND R.rent_total_cost <> 0
GO

-- ==================================================
-- Security Permissions
-- ==================================================

-- Create database users for testing
-- The following users have already been created.
-- Uncomment only when setting up a new database environment.

--IF USER_ID('M00002') IS NULL
    --CREATE USER M00002 WITHOUT LOGIN

--IF USER_ID('M00005') IS NULL
    --CREATE USER M00005 WITHOUT LOGIN
--GO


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


-- Test 6: Administrator accesses members-only view
-- Expected result: No records returned when current user is dbo

SELECT USER_NAME() AS CurrentUser

SELECT * FROM dbo.vwMemberRentalHistory
GO

-- Test 7: Check for ongoing rental records
-- Expected result: Identify rentals with zero total cost
-- Actual result: No records found in current sample data
-- Limitation: Ongoing rental exclusion cannot be directly tested using the current sample data

SELECT rent_id, rent_memberid, rent_total_cost
FROM BikeRental
WHERE rent_total_cost = 0
GO

-- Test 8: Identify members without completed rental history
-- Purpose: Identify members who have no completed rentals
-- Expected result: Display members without completed rentals
-- Actual result: M00001 and M00007


SELECT mem_id, mem_name
FROM Member
WHERE NOT EXISTS (
    SELECT *
    FROM BikeRental
    WHERE rent_memberid = Member.mem_id
    AND rent_total_cost <> 0
)
GO

-- Check whether the identified members exist as database users
-- Actual result: NULL for both members

SELECT USER_ID('M00001') AS DatabaseUserID
SELECT USER_ID('M00007') AS DatabaseUserID
GO