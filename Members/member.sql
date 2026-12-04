
-- Yap Jia Xuan S10272963E T03 ---


-- ==================================================
-- Stored Procedure 1: uspRegisterMember
-- Purpose: Register a new member
-- ==================================================
CREATE OR ALTER PROC uspRegisterMember
    @mem_nric CHAR(9),
    @mem_name VARCHAR(50),
    @mem_dob SMALLDATETIME,
    @mem_address VARCHAR(100),
    @mem_contact VARCHAR(15),
    @mem_email VARCHAR(50),
    @mem_licence_class VARCHAR(2)
AS
BEGIN
    -- Check required information
    IF @mem_nric IS NULL OR @mem_name IS NULL
       OR @mem_address IS NULL OR @mem_contact IS NULL
       OR @mem_email IS NULL OR @mem_dob IS NULL
       OR @mem_licence_class IS NULL
       OR @mem_nric = ''
       OR @mem_name = ''
       OR @mem_address = ''
       OR @mem_contact = ''
       OR @mem_email = ''
       OR @mem_licence_class = ''
    BEGIN
        PRINT 'Required member information is missing';
        RETURN -101 -- Missing information
    END

    -- Check NRIC format
    IF @mem_nric NOT LIKE '[STFGM][0-9][0-9][0-9][0-9][0-9][0-9][0-9][A-Z]'
    BEGIN
        PRINT 'Invalid NRIC format';
        RETURN -102 -- Invalid NRIC format
    END

    -- Check duplicate NRIC
    IF EXISTS (SELECT * FROM Member WHERE mem_nric = @mem_nric)
    BEGIN
        PRINT 'Duplicate NRIC';
        RETURN -103 -- Duplicate NRIC
    END

    -- Check duplicate email
    IF EXISTS (SELECT * FROM Member WHERE mem_email = @mem_email)
    BEGIN
        PRINT 'Duplicate email';
        RETURN -104 -- Duplicate email
    END

    -- Check email format
    IF @mem_email NOT LIKE '%_@_%._%'
    BEGIN
        PRINT 'Invalid email format';
        RETURN -105 -- Invalid email format
    END

    -- Check DOB
    IF @mem_dob > GETDATE()
    BEGIN
        PRINT 'Invalid Date of Birth';
        RETURN -106 -- Future DOB
    END

    -- Check licence class
    IF @mem_licence_class NOT IN ('2B', '2A', '2')
    BEGIN
        PRINT 'Invalid licence class';
        RETURN -107 -- Invalid licence class
    END

    -- Generate Member ID
    DECLARE @mem_id CHAR(6)
    DECLARE @next_id INT

    SELECT @next_id = ISNULL(MAX(CAST(RIGHT(mem_id, 5) AS INT)), 0) + 1
    FROM Member

    SET @mem_id = 'M' + RIGHT('00000' + CAST(@next_id AS VARCHAR(5)), 5)

    -- Insert new member
    INSERT INTO Member
    VALUES (
        @mem_id, @mem_nric, @mem_name, @mem_dob,
        @mem_address, @mem_contact, @mem_email,
        @mem_licence_class, GETDATE(), 'Pending', GETDATE()
    )

    IF @@ERROR <> 0
    BEGIN
        PRINT 'Error';
        RETURN -108 -- Insert error
    END

    RETURN 0 -- Successful
END
GO

-- ==================================================
-- Testing for Stored Procedure 1: uspRegisterMember
-- ==================================================

-- Display member records before testing
SELECT * FROM Member
GO

-- Test 1: Successful member registration
-- Expected result: 0

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765432A',
    @mem_name = 'Tan Wei Ming',
    @mem_dob = '2000-05-15',
    @mem_address = 'Blk 123 Clementi Ave 3',
    @mem_contact = '91234567',
    @mem_email = 'weiming.test@example.com',
    @mem_licence_class = '2B'

SELECT @Status AS Status

-- Verify the newly registered member
SELECT * FROM Member
WHERE mem_nric = 'S8765432A'
GO


-- Test 2: Missing required information (Name)
-- Expected result: -101

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765433B',
    @mem_name = NULL,
    @mem_dob = '2000-06-20',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'jiahui.test@example.com',
    @mem_licence_class = '2A'

SELECT @Status AS Status
GO


-- Test 3: Invalid NRIC format
-- Expected result: -102

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'A8765433B',
    @mem_name = 'Lim Jia Hui',
    @mem_dob = '2000-06-20',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'jiahui.test@example.com',
    @mem_licence_class = '2A'

SELECT @Status AS Status
GO


-- Test 4: Duplicate NRIC
-- Expected result: -103

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765432A',
    @mem_name = 'Lim Jia Hui',
    @mem_dob = '2000-06-20',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'jiahui.test@example.com',
    @mem_licence_class = '2A'

SELECT @Status AS Status
GO


-- Test 5: Duplicate email
-- Expected result: -104

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765433B',
    @mem_name = 'Lim Jia Hui',
    @mem_dob = '2000-06-20',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'weiming.test@example.com',
    @mem_licence_class = '2A'

SELECT @Status AS Status
GO


-- Test 6: Invalid email format
-- Expected result: -105

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765433B',
    @mem_name = 'Lim Jia Hui',
    @mem_dob = '2000-06-20',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'invalidemail',
    @mem_licence_class = '2A'

SELECT @Status AS Status
GO


-- Test 7: Future date of birth
-- Expected result: -106

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765433B',
    @mem_name = 'Lim Jia Hui',
    @mem_dob = '2050-01-01',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'jiahui.test@example.com',
    @mem_licence_class = '2A'

SELECT @Status AS Status
GO


-- Test 8: Invalid licence class
-- Expected result: -107

DECLARE @Status INT

EXEC @Status = uspRegisterMember
    @mem_nric = 'S8765433B',
    @mem_name = 'Lim Jia Hui',
    @mem_dob = '2000-06-20',
    @mem_address = 'Blk 456 Jurong West',
    @mem_contact = '92345678',
    @mem_email = 'jiahui.test@example.com',
    @mem_licence_class = '3'

SELECT @Status AS Status
GO

-- ==================================================
-- Final Verification
-- ==================================================

-- Display all member records after testing
SELECT * FROM Member
GO

-- Verify newly registered member's status and dates
SELECT mem_id, mem_name, mem_join_date,
       mem_status, mem_status_effective_date
FROM Member
WHERE mem_nric = 'S8765432A'
GO

-- ==================================================
-- Stored Procedure 2: uspUpdateMemberDetails
-- Purpose: Update existing member's personal details
-- ==================================================

CREATE OR ALTER PROC uspUpdateMemberDetails
    @mem_id CHAR(6),
    @mem_name VARCHAR(50) = NULL,
    @mem_address VARCHAR(100) = NULL,
    @mem_contact VARCHAR(15) = NULL,
    @mem_email VARCHAR(50) = NULL,
    @mem_licence_class VARCHAR(2) = NULL
AS
BEGIN
    -- Check if member exists
    IF NOT EXISTS (SELECT * FROM Member WHERE mem_id = @mem_id)
        RETURN -201 -- Member does not exist

    -- Check if there is information to update
    IF @mem_name IS NULL AND @mem_address IS NULL
       AND @mem_contact IS NULL AND @mem_email IS NULL
       AND @mem_licence_class IS NULL
        RETURN -202 -- No information provided

    -- Check duplicate email
    IF @mem_email IS NOT NULL
       AND EXISTS (
           SELECT * FROM Member
           WHERE mem_email = @mem_email AND mem_id <> @mem_id
       )
        RETURN -203 -- Duplicate email

    -- Check email format
    IF @mem_email IS NOT NULL AND @mem_email NOT LIKE '%_@_%._%'
        RETURN -204 -- Invalid email format

    -- Check licence class
    IF @mem_licence_class IS NOT NULL
       AND @mem_licence_class NOT IN ('2B', '2A', '2')
        RETURN -205 -- Invalid licence class

    -- Update member information
    UPDATE Member
    SET mem_name = ISNULL(@mem_name, mem_name),
        mem_address = ISNULL(@mem_address, mem_address),
        mem_contact = ISNULL(@mem_contact, mem_contact),
        mem_email = ISNULL(@mem_email, mem_email),
        mem_licence_class = ISNULL(@mem_licence_class, mem_licence_class)
    WHERE mem_id = @mem_id

    IF @@ERROR <> 0
        RETURN -206 -- Update error

    RETURN 0 -- Successful
END
GO

-- ==================================================
-- Testing for Stored Procedure 2: uspUpdateMemberDetails
-- ==================================================

-- Display member records before testing
SELECT * FROM Member
GO

-- Test 1: Successful update
-- Expected result: 0

DECLARE @Status INT

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'M00001',
    @mem_name = 'Tan Wei Ming',
    @mem_address = 'Blk 888 Woodlands Ave 1',
    @mem_contact = '98765432',
    @mem_email = 'weiming.updated@example.com',
    @mem_licence_class = '2A'

SELECT @Status AS Status

-- Verify updated member details
SELECT * FROM Member
WHERE mem_id = 'M00001'
GO


-- Test 2: Member does not exist
-- Expected result: -201

DECLARE @Status INT

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'XXXXXX',
    @mem_name = 'Test Member'

SELECT @Status AS Status
GO


-- Test 3: No information provided
-- Expected result: -202

DECLARE @Status INT

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'M00001'

SELECT @Status AS Status
GO


-- Test 4: Duplicate email
-- Expected result: -203

DECLARE @Status INT
DECLARE @email VARCHAR(50)

-- Get the email of another existing member
SELECT @email = mem_email
FROM Member
WHERE mem_id = 'M00002'

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'M00001',
    @mem_email = @email

SELECT @Status AS Status
GO


-- Test 5: Invalid email format
-- Expected result: -204

DECLARE @Status INT

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'M00001',
    @mem_email = 'invalidemail'

SELECT @Status AS Status
GO


-- Test 6: Invalid licence class
-- Expected result: -205

DECLARE @Status INT

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'M00001',
    @mem_licence_class = '3'

SELECT @Status AS Status
GO

-- Test 7: Update ONLY contact number
-- Expected result: 0

DECLARE @Status INT

EXEC @Status = uspUpdateMemberDetails
    @mem_id = 'M00001',
    @mem_contact = '91112222'

SELECT @Status AS Status

-- Verify that ONLY contact number has changed
SELECT * FROM Member
WHERE mem_id = 'M00001'
GO

-- ==================================================
-- Final Verification
-- ==================================================

-- Display all member records after testing
SELECT * FROM Member
GO

-- Verify updated member information
SELECT * FROM Member
WHERE mem_id = 'M00001'
GO

-- ==================================================
-- Stored Procedure 3: uspUpdateMemberStatus
-- Purpose: Update membership status and effective date
-- ==================================================

CREATE OR ALTER PROCEDURE uspUpdateMemberStatus
    @mem_id CHAR(6),
    @mem_status VARCHAR(15)
AS
BEGIN
    -- Check if member exists
    IF NOT EXISTS (
        SELECT * FROM Member
        WHERE mem_id = @mem_id
    )
    BEGIN
        PRINT 'Member does not exist.'
        RETURN -301 -- Member does not exist
    END

    -- Check valid membership status
    IF @mem_status IS NULL
       OR @mem_status NOT IN ('Pending', 'Active', 'Discontinued')
    BEGIN
        PRINT 'Invalid membership status.'
        RETURN -302 -- Invalid status
    END

    -- Check if status is already the same
    IF EXISTS (
        SELECT * FROM Member
        WHERE mem_id = @mem_id
        AND mem_status = @mem_status
    )
    BEGIN
        PRINT 'Member already has this status.'
        RETURN -303 -- Status already the same
    END

    -- Update membership status and effective date
    UPDATE Member
    SET mem_status = @mem_status,
        mem_status_effective_date = GETDATE()
    WHERE mem_id = @mem_id

    IF @@ERROR <> 0
    BEGIN
        PRINT 'Error updating member status.'
        RETURN -304 -- Update error
    END

    PRINT 'Member status updated successfully.'
    RETURN 0 -- Successful
END
GO

-- ==================================================
-- Testing for Stored Procedure 3: uspUpdateMemberStatus
-- ==================================================

-- Display member records before testing
SELECT mem_id, mem_name, mem_status,
       mem_status_effective_date
FROM Member
GO

-- Test 1: Successful status update to Active
-- Expected result: 0

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'M00001',
    @mem_status = 'Active'

SELECT @Status AS Status

-- Verify updated membership status
SELECT mem_id, mem_name, mem_status,
       mem_status_effective_date
FROM Member
WHERE mem_id = 'M00001'
GO


-- Test 2: Member does not exist
-- Expected result: -301

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'XXXXXX',
    @mem_status = 'Active'

SELECT @Status AS Status
GO


-- Test 3: Invalid membership status
-- Expected result: -302

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'M00001',
    @mem_status = 'Suspended'

SELECT @Status AS Status
GO


-- Test 4: Status is already the same
-- Expected result: -303

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'M00001',
    @mem_status = 'Active'

SELECT @Status AS Status
GO


-- Test 5: Missing membership status
-- Expected result: -302

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'M00001',
    @mem_status = NULL

SELECT @Status AS Status
GO


-- Test 6: Successful status update to Discontinued
-- Expected result: 0

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'M00001',
    @mem_status = 'Discontinued'

SELECT @Status AS Status

-- Verify updated membership status
SELECT mem_id, mem_name, mem_status,
       mem_status_effective_date
FROM Member
WHERE mem_id = 'M00001'
GO


-- Test 7: Successful status update to Pending
-- Expected result: 0

DECLARE @Status INT

EXEC @Status = uspUpdateMemberStatus
    @mem_id = 'M00001',
    @mem_status = 'Pending'

SELECT @Status AS Status

-- Verify updated membership status
SELECT mem_id, mem_name, mem_status,
       mem_status_effective_date
FROM Member
WHERE mem_id = 'M00001'
GO

-- ==================================================
-- Final Verification
-- ==================================================

-- Display all member records after testing
SELECT * FROM Member
GO

-- Verify final membership status and effective date
SELECT mem_id, mem_name, mem_status,
       mem_status_effective_date
FROM Member
WHERE mem_id = 'M00001'
GO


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
