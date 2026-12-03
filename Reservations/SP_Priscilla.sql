/*  Student ID   : S10273832E                                   */
/*  Function     : Creating Reservation                         */
/*  Object       : uspCreateReservation (INSERT on BikeRental)  */
/*                                                              */
/*  Purpose:                                                    */
/*  Creates a motorbike reservation for a member. Validates     */
/*  the input (member, bike category and station exist), checks */
/*  that the member is active, aged 22 to 65, holds the licence */
/*  class required by the bike category, and that the start     */
/*  date and time is not in the past. It then assigns an        */
/*  available motorbike of the requested category at the        */
/*  requested station and inserts a new record into BikeRental  */
/*  (rent_return_date is set to the placeholder '2079-06-06'    */
/*  until the bike is returned). The trigger on BikeRental then */
/*  sets the assigned motorbike's status to 'Not Available'.    */
/*  Returns a negative error code if any validation fails.      */

CREATE PROC uspCreateReservation (@MemberID CHAR(6) = NULL, @BikeCatID CHAR(2) = NULL , @StationID CHAR(3) = NULL, @StartDateTime SMALLDATETIME = NULL, @RentDurationDays TINYINT = NULL)
AS
	DECLARE @MemberAge INTEGER, @MemberLicenceClass VARCHAR(2), @AssignedBike CHAR(5), @MemberStatus VARCHAR(15), @CatLicenceClass VARCHAR(2)

	IF @BikeCatID IS NULL
		RETURN -400 -- Bike category ID cannot be null
	IF @StationID IS NULL
		RETURN -401 -- Station ID cannot be null
	IF @StartDateTime IS NULL
		RETURN -402 -- Start date and time cannot be null
	IF @RentDurationDays IS NULL
		RETURN -403 -- Rent duration in days cannot be null

	IF CAST(@StartDateTime AS TIME) < '07:00'
		RETURN -404 -- Pickup time cannot be earlier than 7:00am

	IF NOT EXISTS (SELECT * FROM Member WHERE mem_id = @MemberID)
		RETURN -405 -- Member does not exist
	IF NOT EXISTS (SELECT * FROM BikeCategory WHERE cat_id = @BikeCatID)
		RETURN -406 -- Bike category does not exist
	IF NOT EXISTS (SELECT * FROM BikeStation WHERE stat_id = @StationID)
		RETURN -407 -- Bike station does not exist
	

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
		IF @MemberAge >= 22 AND @MemberAge <= 65
		BEGIN
			SELECT @MemberLicenceClass = mem_licence_class
			FROM Member
			WHERE mem_id = @MemberID

			SELECT @CatLicenceClass = cat_licence_class
			FROM BikeCategory
			WHERE cat_id = @BikeCatID

			IF @MemberLicenceClass = @CatLicenceClass
				IF @StartDateTime >= GETDATE()
				BEGIN
					SELECT TOP 1 @AssignedBike = b.bike_id
					FROM Motorbike b INNER JOIN BikeCategory c
					ON b.bike_category = c.cat_id
					WHERE b.bike_status = 'Available' AND c.cat_licence_class = @MemberLicenceClass AND b.bike_category = @BikeCatID AND b.bike_station = @StationID
					IF @AssignedBike IS NULL
						RETURN -412 -- No available bike found
					ELSE
					BEGIN
						
						INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
						VALUES (@StartDateTime, @RentDurationDays, '2079-06-06', 0, 0, @MemberID, @AssignedBike)

						IF @@ERROR <> 0
							RETURN -413 -- Insert statement failed
					END
				END
				ELSE
					RETURN -411 -- Start date and time cannot be in the past
			ELSE
				RETURN -410 -- Bike category and licence class mismatch

		END
		ELSE
			RETURN -409 -- Member's age is not between 22 to 65 years old, hence not eligible to rent a bike
	END		
	ELSE
		RETURN -408 -- Member status is not active

RETURN
GO

/*  Function     : Updating Reservation                         */
/*  Object       : uspUpdateReservation (UPDATE on BikeRental)  */
/*                                                              */
/*  Purpose:                                                    */
/*  Changes the start date and time and/or the rental duration  */
/*  of an existing reservation. Parameters left NULL keep their */
/*  current values. Validates that the reservation exists,      */
/*  belongs to the member, has not been returned and has not    */
/*  started, that the new start date and time is not in the     */
/*  past and that the duration is at least 1 day. Returns a     */
/*  negative error code if any validation fails or nothing      */
/*  was updated.                                                */
CREATE PROC uspUpdateReservation (@RentID INT = NULL, @MemberID CHAR(6) = NULL,
                                  @NewStartDateTime SMALLDATETIME = NULL,
                                  @NewRentDurationDays TINYINT = NULL)
AS
	DECLARE @CurMemberID CHAR(6), @CurStart SMALLDATETIME, @CurReturn SMALLDATETIME, @Rows INT
	DECLARE @Changed TABLE (rent_id INT)

	IF @RentID IS NULL
		RETURN -420 -- Rent ID cannot be null
	IF @MemberID IS NULL
		RETURN -421 -- Member ID cannot be null
	IF @NewStartDateTime IS NULL AND @NewRentDurationDays IS NULL
		RETURN -422 -- Nothing to update

	SELECT @CurMemberID = rent_memberid, @CurStart = rent_start_date, @CurReturn = rent_return_date
	FROM BikeRental
	WHERE rent_id = @RentID

	IF @CurMemberID IS NULL
		RETURN -423 -- Reservation does not exist
	IF @CurMemberID <> @MemberID
		RETURN -424 -- Reservation does not belong to this member
	IF @CurReturn <> '2079-06-06'
		RETURN -425 -- Bike already returned, reservation cannot be changed
	IF @CurStart <= GETDATE()
		RETURN -426 -- Rental has already started, reservation cannot be changed
	IF @NewStartDateTime IS NOT NULL AND @NewStartDateTime < GETDATE()
		RETURN -427 -- New start date and time cannot be in the past
	IF @NewRentDurationDays = 0
		RETURN -428 -- Rent duration must be at least 1 day

	UPDATE BikeRental
	SET    rent_start_date = ISNULL(@NewStartDateTime, rent_start_date),
	       rent_duration   = ISNULL(@NewRentDurationDays, rent_duration)
	OUTPUT inserted.rent_id INTO @Changed
	WHERE  rent_id = @RentID
	  AND  rent_return_date = '2079-06-06'
	  AND  rent_start_date > GETDATE()

	IF @@ERROR <> 0
		RETURN -429 -- Update statement failed
	SELECT @Rows = COUNT(*) FROM @Changed
	IF @Rows = 0
		RETURN -430 -- Reservation changed or started while updating, nothing updated

RETURN
GO

/*  Function     : Deleting Reservation                         */
/*  Object       : uspDeleteReservation (DELETE on BikeRental)  */
/*                                                              */
/*  Purpose:                                                    */
/*  Cancels a reservation by deleting its BikeRental record.    */
/*  Validates that the reservation exists, belongs to the       */
/*  member, has not been returned and has not started, so that  */
/*  rental history is never deleted. The trigger on BikeRental  */
/*  then sets the bike's status back to 'Available'. Returns a  */
/*  negative error code if any validation fails or nothing      */
/*  was deleted.                                                */
CREATE PROC uspDeleteReservation (@RentID INT = NULL, @MemberID CHAR(6) = NULL)
AS
	DECLARE @CurMemberID CHAR(6), @CurStart SMALLDATETIME, @CurReturn SMALLDATETIME, @Rows INT
	DECLARE @Changed TABLE (rent_id INT)

	IF @RentID IS NULL
		RETURN -440 -- Rent ID cannot be null
	IF @MemberID IS NULL
		RETURN -441 -- Member ID cannot be null

	SELECT @CurMemberID = rent_memberid, @CurStart = rent_start_date, @CurReturn = rent_return_date
	FROM BikeRental
	WHERE rent_id = @RentID

	IF @CurMemberID IS NULL
		RETURN -442 -- Reservation does not exist
	IF @CurMemberID <> @MemberID
		RETURN -443 -- Reservation does not belong to this member
	IF @CurReturn <> '2079-06-06'
		RETURN -444 -- Bike already returned, rental record cannot be deleted
	IF @CurStart <= GETDATE()
		RETURN -445 -- Rental has already started, reservation cannot be cancelled

	DELETE FROM BikeRental
	OUTPUT deleted.rent_id INTO @Changed
	WHERE  rent_id = @RentID
	  AND  rent_return_date = '2079-06-06'
	  AND  rent_start_date > GETDATE()

	IF @@ERROR <> 0
		RETURN -446 -- Delete statement failed
	SELECT @Rows = COUNT(*) FROM @Changed
	IF @Rows = 0
		RETURN -447 -- Reservation changed or started while deleting, nothing deleted

RETURN
GO



DROP PROC uspCreateReservation
DROP PROC uspUpdateReservation
DROP PROC uspDeleteReservation
