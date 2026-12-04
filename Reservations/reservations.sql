USE MBikeRental
GO

/*  Student Name : Tan Yi Ru Priscilla                          */
/*  Student ID   : S10273832E                                   */
/*  Function     : Creating Reservation                         */
/*  Object       : uspCreateReservation (INSERT on BikeRental)  */
/*                                                              */
/*  Purpose:                                                    */
/*  Creates a motorbike reservation for a member. Validates     */
/*  the input, the member and the pickup time, then assigns     */
/*  a bike that is free on the requested days and inserts       */
/*  the BikeRental record. Returns a negative error code if     */
/*  any step fails.                                             */


DROP PROC IF EXISTS uspCreateReservation
GO

CREATE PROC uspCreateReservation (@MemberID CHAR(6) = NULL, @BikeCatID CHAR(2) = NULL , @StationID CHAR(3) = NULL, @StartDateTime SMALLDATETIME = NULL, @RentDurationDays TINYINT = NULL)
AS
	DECLARE @MemberAge INTEGER, @MemberLicenceClass VARCHAR(2), @AssignedBike CHAR(5), @MemberStatus VARCHAR(15), @CatLicenceClass VARCHAR(2)

	IF @BikeCatID IS NULL
	BEGIN
		PRINT 'Bike category ID cannot be null'
		RETURN -400
	END
	IF @StationID IS NULL
	BEGIN
		PRINT 'Station ID cannot be null'
		RETURN -401
	END
	IF @StartDateTime IS NULL
	BEGIN
		PRINT 'Start date and time cannot be null'
		RETURN -402
	END
	IF @RentDurationDays IS NULL
	BEGIN
		PRINT 'Rent duration in days cannot be null'
		RETURN -403
	END

	IF @RentDurationDays = 0
	BEGIN
		PRINT 'Rent duration must be at least 1 day'
		RETURN -404
	END

	IF CAST(@StartDateTime AS TIME) < '07:00'
	BEGIN
		PRINT 'Pickup time cannot be earlier than 7:00am'
		RETURN -405
	END

	IF NOT EXISTS (SELECT * FROM Member WHERE mem_id = @MemberID)
	BEGIN
		PRINT 'Member does not exist'
		RETURN -406
	END
	IF NOT EXISTS (SELECT * FROM BikeCategory WHERE cat_id = @BikeCatID)
	BEGIN
		PRINT 'Bike category does not exist'
		RETURN -407
	END
	IF NOT EXISTS (SELECT * FROM BikeStation WHERE stat_id = @StationID)
	BEGIN
		PRINT 'Bike station does not exist'
		RETURN -408
	END


	SELECT @MemberStatus = mem_status
	FROM Member
	WHERE mem_id = @MemberID

	IF @MemberStatus = 'Active'
	BEGIN
		SELECT @MemberAge =
			DATEDIFF(YEAR, mem_dob, GETDATE())
			- CASE
				WHEN DATEADD(YEAR,
					DATEDIFF(YEAR, mem_dob, GETDATE()),
					mem_dob) > GETDATE()
				THEN 1
				ELSE 0
			  END
		FROM Member
		WHERE mem_id = @MemberID
		IF @MemberAge >= 22 AND @MemberAge <= 65   -- eligible age range
		BEGIN
			SELECT @MemberLicenceClass = mem_licence_class
			FROM Member
			WHERE mem_id = @MemberID

			SELECT @CatLicenceClass = cat_licence_class
			FROM BikeCategory
			WHERE cat_id = @BikeCatID

			IF @MemberLicenceClass = @CatLicenceClass   -- member's licence must match the bike category
				IF @StartDateTime >= GETDATE()
				BEGIN
					-- Pick a bike of the requested category and station that is in service and free on every requested day.
					-- A rental occupies the calendar days from its start date for its duration. Two rentals cannot share a day
					-- (pickup is from 7:00am, return by 7:00pm), so a booked bike can still be booked for other days. An unreturned rental whose last day has
					-- passed (overdue) occupies the bike until it is returned, so the bike cannot be booked.
					-- A booked bike shows 'Not Available', so that status only means out of service when no open rental explains it.
					SELECT TOP 1 @AssignedBike = b.bike_id
					FROM Motorbike b
					WHERE b.bike_category = @BikeCatID
					  AND b.bike_station = @StationID
					  AND (b.bike_status = 'Available'
					       OR EXISTS (SELECT 1
					                  FROM BikeRental o
					                  WHERE o.rent_bikeid = b.bike_id
					                    AND o.rent_total_cost = 0))
					  AND NOT EXISTS (
					      SELECT 1
					      FROM BikeRental r
					      WHERE r.rent_bikeid = b.bike_id
					        AND r.rent_total_cost = 0
					        AND CAST(r.rent_start_date AS DATE) <= DATEADD(DAY, @RentDurationDays - 1, CAST(@StartDateTime AS DATE))
					        AND CASE WHEN DATEADD(DAY, r.rent_duration - 1, CAST(r.rent_start_date AS DATE)) < CAST(GETDATE() AS DATE)
					                 THEN CAST('9999-12-31' AS DATE)   -- overdue and not returned: occupies the bike until it is returned
					                 ELSE DATEADD(DAY, r.rent_duration - 1, CAST(r.rent_start_date AS DATE))
					            END >= CAST(@StartDateTime AS DATE)
					  )
					ORDER BY b.bike_id
					IF @AssignedBike IS NULL
					BEGIN
						PRINT 'No available bike found for the requested days'
						RETURN -413
					END
					ELSE
					BEGIN

						-- TRY...CATCH is used such that if the trigger on BikeRental rejects the insert, it rolls
						-- back and aborts the batch, so an @@ERROR check after the insert would never run. CATCH still catches it.
						BEGIN TRY
							-- Team convention: rent_return_date = '2079-06-06' is a placeholder (column cannot be NULL), rent_extra_km = 0,
							-- rent_total_cost = 0 means 'not yet returned'. The trigger on BikeRental then sets the bike to 'Not Available'.
							INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
							VALUES (@StartDateTime, @RentDurationDays, '2079-06-06', 0, 0, @MemberID, @AssignedBike)
						END TRY
						BEGIN CATCH
							PRINT ERROR_MESSAGE() -- shows why the insert failed (e.g. the trigger's message)
							PRINT 'Insert statement failed (constraint, foreign key or trigger rejection)'
							RETURN -414
						END CATCH
					END
				END
				ELSE
				BEGIN
					PRINT 'Start date and time cannot be in the past'
					RETURN -412
				END
			ELSE
			BEGIN
				PRINT 'Bike category and licence class mismatch'
				RETURN -411
			END

		END
		ELSE
		BEGIN
			PRINT 'Member''s age is not between 22 to 65 years old, hence not eligible to rent a bike'
			RETURN -410
		END
	END
	ELSE
	BEGIN
		PRINT 'Member status is not active'
		RETURN -409
	END

	PRINT 'Reservation created successfully.'
RETURN
GO


/* ================== TEST CALLS - Create Reservation ================== */

DECLARE @Status INT, @FirstRentID INT

BEGIN TRAN

-- Create Case 1: Successful booking, 22 to 26 Dec (expect 0)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase1
SELECT @FirstRentID = MAX(rent_id) FROM BikeRental
-- Show the new reservation (rent_return_date = 2079-06-06 and rent_total_cost = 0 mean not yet returned)
SELECT * FROM BikeRental WHERE rent_id = @FirstRentID
-- Show the status of the assigned bike (expect 'Not Available', set by the trigger on BikeRental)
SELECT bike_id, bike_status FROM Motorbike
WHERE bike_id = (SELECT rent_bikeid FROM BikeRental WHERE rent_id = @FirstRentID)

-- Create Case 2: Bike category does not exist (expect -407)
EXEC @Status = uspCreateReservation 'M00002', 'C9', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase2

-- Create Case 3: Member does not exist (expect -406)
EXEC @Status = uspCreateReservation 'M00010', 'C1', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase3

-- Create Case 4: Bike station does not exist (expect -408)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S99', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase4

-- Create Case 5: Member status is not active (expect -409)
EXEC @Status = uspCreateReservation 'M00001', 'C1', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase5

-- Create Case 6: Start date and time is in the past (expect -412)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S01', '2025-01-01 07:00', 5
SELECT @Status AS CreateCase6

-- Create Case 7: No available bike found (expect -413)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase7

-- Create Case 8: Bike category and licence class mismatch (expect -411)
EXEC @Status = uspCreateReservation 'M00005', 'C3', 'S04', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase8

-- Create Case 9: Bike category ID is NULL (expect -400)
EXEC @Status = uspCreateReservation 'M00002', NULL, 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase9

-- Create Case 10: Pickup time is earlier than 7:00am (expect -405)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 06:30', 5
SELECT @Status AS CreateCase10

-- Create Case 11: Rent duration is 0 days (expect -404)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 0
SELECT @Status AS CreateCase11

-- Create Case 12: Same days again, so the bike from Case 1 is already booked
-- (expect 0 with a DIFFERENT bike, or -413 if there is no other bike left at S06 in category C1)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-24 09:00', 2
SELECT @Status AS CreateCase12

-- Create Case 13: The day after Case 1 ends (27 Dec), so the Case 1 bike can be booked again even though
-- its status is 'Not Available' (expect 0 with the SAME bike as Case 1)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-27 07:00', 1
SELECT @Status AS CreateCase13

-- Compare the bikes assigned in Cases 1, 12 and 13
SELECT rent_id, rent_start_date, rent_duration, rent_bikeid
FROM BikeRental WHERE rent_id >= @FirstRentID ORDER BY rent_id

ROLLBACK TRAN
GO


/*  Student Name : Tan Yi Ru Priscilla                          */
/*  Student ID   : S10273832E                                   */
/*  Function     : Updating Reservation                         */
/*  Object       : uspUpdateReservation (UPDATE on BikeRental)  */
/*                                                              */
/*  Purpose:                                                    */
/*  Changes the start date and time and/or the duration of a    */
/*  reservation that has not started or been returned.          */
/*  Returns a negative error code if validation fails or        */
/*  nothing was updated.                                        */


DROP PROC IF EXISTS uspUpdateReservation
GO

CREATE PROC uspUpdateReservation (@RentID INT = NULL, @MemberID CHAR(6) = NULL,
                                  @NewStartDateTime SMALLDATETIME = NULL,
                                  @NewRentDurationDays TINYINT = NULL)
AS
	DECLARE @CurMemberID CHAR(6), @CurStart SMALLDATETIME, @CurDuration TINYINT, @CurCost SMALLMONEY, @CurBike CHAR(5)
	DECLARE @EffStart SMALLDATETIME, @EffDuration TINYINT, @Rows INT
	DECLARE @Changed TABLE (rent_id INT)

	IF @RentID IS NULL
	BEGIN
		PRINT 'Rent ID cannot be null'
		RETURN -420
	END
	IF @MemberID IS NULL
	BEGIN
		PRINT 'Member ID cannot be null'
		RETURN -421
	END
	IF @NewStartDateTime IS NULL AND @NewRentDurationDays IS NULL
	BEGIN
		PRINT 'Nothing to update'
		RETURN -422
	END

	SELECT @CurMemberID = rent_memberid, @CurStart = rent_start_date, @CurDuration = rent_duration,
		@CurCost = rent_total_cost, @CurBike = rent_bikeid
	FROM BikeRental
	WHERE rent_id = @RentID

	IF @CurMemberID IS NULL
	BEGIN
		PRINT 'Reservation does not exist'
		RETURN -423
	END
	IF @CurMemberID <> @MemberID
	BEGIN
		PRINT 'Reservation does not belong to this member'
		RETURN -424
	END
	IF @CurCost <> 0   -- rent_total_cost = 0 means not yet returned
	BEGIN
		PRINT 'Bike already returned (cost recorded), reservation cannot be changed'
		RETURN -425
	END
	IF @CurStart <= GETDATE()
	BEGIN
		PRINT 'Rental has already started, reservation cannot be changed'
		RETURN -426
	END
	IF @NewStartDateTime IS NOT NULL AND @NewStartDateTime < GETDATE()
	BEGIN
		PRINT 'New start date and time cannot be in the past'
		RETURN -427
	END
	IF @NewStartDateTime IS NOT NULL AND CAST(@NewStartDateTime AS TIME) < '07:00'
	BEGIN
		PRINT 'Pickup time cannot be earlier than 7:00am'
		RETURN -431
	END
	IF @NewRentDurationDays = 0
	BEGIN
		PRINT 'Rent duration must be at least 1 day'
		RETURN -428
	END

	-- Parameters left NULL keep their current values. The reserved bike must have no other open rental on any of the new days
	SET @EffStart = ISNULL(@NewStartDateTime, @CurStart)
	SET @EffDuration = ISNULL(@NewRentDurationDays, @CurDuration)
	IF EXISTS (
	    SELECT 1
	    FROM BikeRental r
	    WHERE r.rent_bikeid = @CurBike
	      AND r.rent_id <> @RentID
	      AND r.rent_total_cost = 0
	      AND CAST(r.rent_start_date AS DATE) <= DATEADD(DAY, @EffDuration - 1, CAST(@EffStart AS DATE))
	      AND CASE WHEN DATEADD(DAY, r.rent_duration - 1, CAST(r.rent_start_date AS DATE)) < CAST(GETDATE() AS DATE)
	               THEN CAST('9999-12-31' AS DATE)   -- overdue and not returned: occupies the bike until it is returned
	               ELSE DATEADD(DAY, r.rent_duration - 1, CAST(r.rent_start_date AS DATE))
	          END >= CAST(@EffStart AS DATE)
	)
	BEGIN
		PRINT 'The bike is already booked by another rental on the new days'
		RETURN -432
	END

	UPDATE BikeRental
	SET    rent_start_date = @EffStart,
	       rent_duration   = @EffDuration
	OUTPUT inserted.rent_id INTO @Changed
	WHERE  rent_id = @RentID
	  AND  rent_total_cost = 0
	  AND  rent_start_date > GETDATE()

	IF @@ERROR <> 0
	BEGIN
		PRINT 'Update statement failed'
		RETURN -429
	END
	SELECT @Rows = COUNT(*) FROM @Changed
	IF @Rows = 0
	BEGIN
		PRINT 'Reservation changed or started while updating, nothing updated'
		RETURN -430
	END

	PRINT 'Reservation updated successfully.'
RETURN
GO


/* ================== TEST CALLS - Update Reservation ================== */

DECLARE @Status INT, @RentID INT, @BikeID CHAR(5), @ReturnedRentID INT

BEGIN TRAN

-- Setup: create a reservation to work with, 22 to 26 Dec (expect 0)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5
SELECT @Status AS SetupResult
IF @Status <> 0
BEGIN
    PRINT 'Setup failed - no reservation was created. Check SetupResult and the bike/member data.'
    ROLLBACK TRAN
    RETURN
END

SELECT @RentID = MAX(rent_id) FROM BikeRental
SELECT @BikeID = rent_bikeid FROM BikeRental WHERE rent_id = @RentID

-- Setup: a rental that has already been returned (cost recorded), inserted directly for the tests
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-11-01 09:00', 1, '2026-11-01 17:00', 0, 50, 'M00002', @BikeID)
SET @ReturnedRentID = SCOPE_IDENTITY()

SELECT * FROM BikeRental WHERE rent_id IN (@RentID, @ReturnedRentID)
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available' (trigger on BikeRental)

-- Setup: another open rental of the same bike on 10 Jan 2027, used for the overlap test
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2027-01-10 09:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)

-- Update Case 1: Successful update of duration only (expect 0)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, 7
SELECT @Status AS UpdateCase1
SELECT * FROM BikeRental WHERE rent_id = @RentID   -- rent_duration = 7, start date unchanged

-- Update Case 2: Successful update of start date/time only (expect 0)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2026-12-25 09:00', NULL
SELECT @Status AS UpdateCase2
SELECT * FROM BikeRental WHERE rent_id = @RentID   -- start = 25 Dec 09:00, duration still 7

-- Update Case 3: Successful update of both (expect 0)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2026-12-28 08:00', 3
SELECT @Status AS UpdateCase3
SELECT * FROM BikeRental WHERE rent_id = @RentID

-- Update Case 4: Rent ID is NULL (expect -420)
EXEC @Status = uspUpdateReservation NULL, 'M00002', '2026-12-28 08:00', 3
SELECT @Status AS UpdateCase4

-- Update Case 5: Member ID is NULL (expect -421)
EXEC @Status = uspUpdateReservation @RentID, NULL, '2026-12-28 08:00', 3
SELECT @Status AS UpdateCase5

-- Update Case 6: Nothing to update (expect -422)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, NULL
SELECT @Status AS UpdateCase6

-- Update Case 7: Reservation does not exist (expect -423)
EXEC @Status = uspUpdateReservation 99999, 'M00002', '2026-12-28 08:00', 3
SELECT @Status AS UpdateCase7

-- Update Case 8: Reservation belongs to another member (expect -424)
EXEC @Status = uspUpdateReservation @RentID, 'M00001', '2026-12-28 08:00', 3
SELECT @Status AS UpdateCase8

-- Update Case 9: Bike already returned (expect -425)
EXEC @Status = uspUpdateReservation @ReturnedRentID, 'M00002', NULL, 4
SELECT @Status AS UpdateCase9

-- Update Case 10: New start date in the past (expect -427)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2025-01-01 07:00', NULL
SELECT @Status AS UpdateCase10

-- Update Case 11: New pickup time is earlier than 7:00am (expect -431)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2026-12-28 06:30', NULL
SELECT @Status AS UpdateCase11

-- Update Case 12: Duration of 0 days (expect -428)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, 0
SELECT @Status AS UpdateCase12

-- Update Case 13: New days overlap another rental of the same bike (9 to 11 Jan overlaps 10 Jan) (expect -432)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2027-01-09 08:00', 3
SELECT @Status AS UpdateCase13
SELECT * FROM BikeRental WHERE rent_id = @RentID   -- unchanged: still 28 Dec, 3 days

-- Update Case 14: New days are right after the other rental (11 to 12 Jan) (expect 0)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2027-01-11 08:00', 2
SELECT @Status AS UpdateCase14

-- Update Case 15: Rental already started (expect -426)
-- (simulate a rental that has started: move the start date to yesterday)
UPDATE BikeRental SET rent_start_date = DATEADD(DAY, -1, GETDATE()) WHERE rent_id = @RentID
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, 4
SELECT @Status AS UpdateCase15

ROLLBACK TRAN
GO


/*  Student Name : Tan Yi Ru Priscilla                          */
/*  Student ID   : S10273832E                                   */
/*  Function     : Deleting Reservation                         */
/*  Object       : uspDeleteReservation (DELETE on BikeRental)  */
/*                                                              */
/*  Purpose:                                                    */
/*  Cancels a reservation by deleting its BikeRental record,    */
/*  if it has not started or been returned. Returns a           */
/*  negative error code if validation fails or nothing was      */
/*  deleted.                                                    */


DROP PROC IF EXISTS uspDeleteReservation
GO

CREATE PROC uspDeleteReservation (@RentID INT = NULL, @MemberID CHAR(6) = NULL)
AS
	DECLARE @CurMemberID CHAR(6), @CurStart SMALLDATETIME, @CurCost SMALLMONEY, @Rows INT
	DECLARE @Changed TABLE (rent_id INT)

	IF @RentID IS NULL
	BEGIN
		PRINT 'Rent ID cannot be null'
		RETURN -440
	END
	IF @MemberID IS NULL
	BEGIN
		PRINT 'Member ID cannot be null'
		RETURN -441
	END

	SELECT @CurMemberID = rent_memberid, @CurStart = rent_start_date, @CurCost = rent_total_cost
	FROM BikeRental
	WHERE rent_id = @RentID

	IF @CurMemberID IS NULL
	BEGIN
		PRINT 'Reservation does not exist'
		RETURN -442
	END
	IF @CurMemberID <> @MemberID
	BEGIN
		PRINT 'Reservation does not belong to this member'
		RETURN -443
	END
	IF @CurCost <> 0   -- returned rentals are kept as the record of what the member was charged
	BEGIN
		PRINT 'Bike already returned (cost recorded), rental record cannot be deleted'
		RETURN -444
	END
	-- 'Started rentals cannot be cancelled' is a rule of this SP only. The trigger just protects returned rentals,
	-- so staff can still remove a no-show booking with a direct DELETE. The trigger frees the bike if it has no other open rental.
	IF @CurStart <= GETDATE()
	BEGIN
		PRINT 'Rental has already started, reservation cannot be cancelled'
		RETURN -445
	END

	DELETE FROM BikeRental
	OUTPUT deleted.rent_id INTO @Changed
	WHERE  rent_id = @RentID
	  AND  rent_total_cost = 0
	  AND  rent_start_date > GETDATE()

	IF @@ERROR <> 0
	BEGIN
		PRINT 'Delete statement failed'
		RETURN -446
	END
	SELECT @Rows = COUNT(*) FROM @Changed
	IF @Rows = 0
	BEGIN
		PRINT 'Reservation changed or started while deleting, nothing deleted'
		RETURN -447
	END

	PRINT 'Reservation cancelled successfully.'
RETURN
GO


/* ================== TEST CALLS - Delete Reservation ================== */

DECLARE @Status INT, @RentID INT, @BikeID CHAR(5), @ReturnedRentID INT

BEGIN TRAN

-- Setup: create a reservation to work with, 22 to 26 Dec (expect 0)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5
SELECT @Status AS SetupResult
IF @Status <> 0
BEGIN
    PRINT 'Setup failed - no reservation was created. Check SetupResult and the bike/member data.'
    ROLLBACK TRAN
    RETURN
END

SELECT @RentID = MAX(rent_id) FROM BikeRental
SELECT @BikeID = rent_bikeid FROM BikeRental WHERE rent_id = @RentID

-- Setup: a rental that has already been returned (cost recorded), inserted directly for the tests
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-11-01 09:00', 1, '2026-11-01 17:00', 0, 50, 'M00002', @BikeID)
SET @ReturnedRentID = SCOPE_IDENTITY()

SELECT * FROM BikeRental WHERE rent_id IN (@RentID, @ReturnedRentID)
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available' (trigger on BikeRental)

-- Delete Case 1: Rent ID is NULL (expect -440)
EXEC @Status = uspDeleteReservation NULL, 'M00002'
SELECT @Status AS DeleteCase1

-- Delete Case 2: Member ID is NULL (expect -441)
EXEC @Status = uspDeleteReservation @RentID, NULL
SELECT @Status AS DeleteCase2

-- Delete Case 3: Reservation does not exist (expect -442)
EXEC @Status = uspDeleteReservation 99999, 'M00002'
SELECT @Status AS DeleteCase3

-- Delete Case 4: Reservation belongs to another member (expect -443)
EXEC @Status = uspDeleteReservation @RentID, 'M00001'
SELECT @Status AS DeleteCase4

-- Delete Case 5: Bike already returned (expect -444)
EXEC @Status = uspDeleteReservation @ReturnedRentID, 'M00002'
SELECT @Status AS DeleteCase5

-- Delete Case 6: Rental already started (expect -445)
-- (simulate a rental that has started: move the start date to yesterday)
UPDATE BikeRental SET rent_start_date = DATEADD(DAY, -1, GETDATE()) WHERE rent_id = @RentID
EXEC @Status = uspDeleteReservation @RentID, 'M00002'
SELECT @Status AS DeleteCase6

-- Delete Case 7: Successful cancellation (expect 0)
-- (move the start date back to the future so the reservation can be cancelled)
UPDATE BikeRental SET rent_start_date = '2026-12-22 07:00' WHERE rent_id = @RentID
EXEC @Status = uspDeleteReservation @RentID, 'M00002'
SELECT @Status AS DeleteCase7
SELECT * FROM BikeRental WHERE rent_id = @RentID   -- expect no rows
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Available' (trigger on BikeRental)

-- Delete Case 8: The cancelled days can be booked again (expect 0 and the SAME bike as the cancelled booking)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5
SELECT @Status AS DeleteCase8,
       (SELECT TOP 1 rent_bikeid FROM BikeRental ORDER BY rent_id DESC) AS NewBike,
       @BikeID AS CancelledBike
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available' again

ROLLBACK TRAN
GO