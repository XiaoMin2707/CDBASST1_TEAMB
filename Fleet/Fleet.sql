/**  Student Name : Ng Sook Min Calista                          **/
/**  Student ID   : S10268653F                                   **/
/**  Objects      : uspAddMotorbike     (INSERT on Motorbike)    **/
/**                 uspUpdateBikeStatus (UPDATE on Motorbike)    **/
/**                                                              **/
/**  Team conventions used:                                      **/
/**   - rent_total_cost = 0 means a rental is not yet returned   **/
/**   - 'Not Available' is set/cleared by the BikeRental         **/
/**     triggers when a bike is booked/returned/cancelled, so    **/
/**     staff cannot set it manually here                        **/



/**  uspAddMotorbike                                             **/
/**  Adds a new motorbike to the fleet as 'Available'.           **/
/**                                                              **/
/**  Status values:                                              **/
/**     0   successful                                           **/
/**   -601  missing information                                  **/
/**   -602  duplicate bike ID                                    **/
/**   -603  duplicate plate number                               **/
/**   -604  category does not exist                              **/
/**   -605  station does not exist                               **/
/**   -606  engine cc is not more than 0                         **/
/**   -607  engine cc does not match the category licence class  **/
/**   -608  insert error                                         **/
DROP PROCEDURE IF EXISTS uspAddMotorbike;
GO

CREATE PROC uspAddMotorbike
    @BikeID CHAR(5),            -- new bike ID, e.g. 'B0009'
    @PlateNumber VARCHAR(8),    -- licence plate, must be unique
    @Brand VARCHAR(15),
    @Model VARCHAR(20),
    @EngineCC DECIMAL(5,1),
    @CategoryID CHAR(2),        -- must exist in BikeCategory
    @StationID CHAR(3)          -- must exist in BikeStation
AS
    DECLARE @CatLicence VARCHAR(2)

    /** Check 1: all information must be supplied **/
    IF @BikeID IS NULL OR @PlateNumber IS NULL OR @Brand IS NULL OR @Model IS NULL
       OR @EngineCC IS NULL OR @CategoryID IS NULL OR @StationID IS NULL
    BEGIN
        PRINT 'Error: All bike details (ID, plate, brand, model, engine cc, category, station) are required.'
        RETURN -601
    END

    /** Check 2: bike ID must be new **/
    IF EXISTS (SELECT * FROM Motorbike WHERE bike_id = @BikeID)
    BEGIN
        PRINT 'Error: Bike ID ' + @BikeID + ' already exists.'
        RETURN -602
    END

    /** Check 3: plate number must be unique **/
    IF EXISTS (SELECT * FROM Motorbike WHERE bike_plate_number = @PlateNumber)
    BEGIN
        PRINT 'Error: Plate number ' + @PlateNumber + ' is already registered to another bike.'
        RETURN -603
    END

    /** Check 4: category must exist **/
    IF NOT EXISTS (SELECT * FROM BikeCategory WHERE cat_id = @CategoryID)
    BEGIN
        PRINT 'Error: Bike category ' + @CategoryID + ' does not exist.'
        RETURN -604
    END

    /** Check 5: station must exist **/
    IF NOT EXISTS (SELECT * FROM BikeStation WHERE stat_id = @StationID)
    BEGIN
        PRINT 'Error: Bike station ' + @StationID + ' does not exist.'
        RETURN -605
    END

    /** Check 6: engine cc must be positive **/
    IF @EngineCC <= 0
    BEGIN
        PRINT 'Error: Engine cc must be more than 0.'
        RETURN -606
    END

    /** Check 7: engine cc must fit the category's licence class **/
    -- 2B: up to 200cc, 2A: 201-400cc, 2: above 400cc
    SELECT @CatLicence = cat_licence_class FROM BikeCategory WHERE cat_id = @CategoryID
    IF (@CatLicence = '2B' AND @EngineCC > 200)
       OR (@CatLicence = '2A' AND (@EngineCC <= 200 OR @EngineCC > 400))
       OR (@CatLicence = '2' AND @EngineCC <= 400)
    BEGIN
        PRINT 'Error: ' + CAST(@EngineCC AS VARCHAR(10)) + 'cc does not match category '
            + @CategoryID + ' (licence class ' + @CatLicence + ').'
        RETURN -607
    END

    INSERT INTO Motorbike (bike_id, bike_plate_number, bike_brand, bike_model,
                           bike_engine_cc, bike_status, bike_category, bike_station)
    VALUES (@BikeID, @PlateNumber, @Brand, @Model, @EngineCC,
            'Available', @CategoryID, @StationID)

    /** Check 8: insert must succeed **/
    IF @@ERROR <> 0
    BEGIN
        PRINT 'Error: Bike ' + @BikeID + ' could not be added.'
        RETURN -608
    END

    PRINT 'Bike ' + @BikeID + ' (' + @PlateNumber + ') added to station ' + @StationID + ' as Available.'
RETURN 0
GO


/**  uspUpdateBikeStatus                                         **/
/**  Staff change a bike's status: Available, Maintenance or     **/
/**  Retired. 'Not Available' is handled by the triggers.        **/
/**                                                              **/
/**  Status values:                                              **/
/**     0   successful                                           **/
/**   -701  missing information                                  **/
/**   -702  bike does not exist                                  **/
/**   -703  invalid status                                       **/
/**   -704  status is already the same                           **/
/**   -705  bike has an unreturned rental (booked or out)        **/
/**   -706  retired bike cannot change status                    **/
/**   -707  update error                                         **/
DROP PROCEDURE IF EXISTS uspUpdateBikeStatus;
GO

CREATE PROC uspUpdateBikeStatus
    @BikeID CHAR(5),            -- bike to change
    @Status VARCHAR(15)         -- Available / Maintenance / Retired
AS
    DECLARE @CurStatus VARCHAR(15)

    /** Check 1: all information must be supplied **/
    IF @BikeID IS NULL OR @Status IS NULL
    BEGIN
        PRINT 'Error: Bike ID and new status are required.'
        RETURN -701
    END

    /** Check 2: bike must exist **/
    SELECT @CurStatus = bike_status FROM Motorbike WHERE bike_id = @BikeID
    IF @CurStatus IS NULL
    BEGIN
        PRINT 'Error: Bike ' + @BikeID + ' does not exist.'
        RETURN -702
    END

    /** Check 3: only these statuses can be set by staff **/
    IF @Status NOT IN ('Available', 'Maintenance', 'Retired')
    BEGIN
        PRINT 'Error: ''' + @Status + ''' is not valid. Use Available, Maintenance or Retired '
            + '(Not Available is set automatically when a bike is booked).'
        RETURN -703
    END

    /** Check 4: a retired bike is permanently out of service **/
    IF @CurStatus = 'Retired'
    BEGIN
        PRINT 'Error: Bike ' + @BikeID + ' is retired and its status cannot be changed.'
        RETURN -706
    END

    /** Check 5: no changes while the bike is booked or out on rental **/
    -- Stops staff from freeing a booked bike (double booking)
    -- or taking it out of service while a member has it
    IF EXISTS (SELECT * FROM BikeRental
               WHERE rent_bikeid = @BikeID AND rent_total_cost = 0)
    BEGIN
        PRINT 'Error: Bike ' + @BikeID + ' has an unreturned rental, so its status cannot be changed.'
        RETURN -705
    END

    /** Check 6: new status must be different **/
    IF @CurStatus = @Status
    BEGIN
        PRINT 'Error: Bike ' + @BikeID + ' is already ' + @Status + '.'
        RETURN -704
    END

    UPDATE Motorbike
    SET bike_status = @Status
    WHERE bike_id = @BikeID

    /** Check 7: update must succeed **/
    IF @@ERROR <> 0
    BEGIN
        PRINT 'Error: Status of bike ' + @BikeID + ' could not be updated.'
        RETURN -707
    END

    PRINT 'Bike ' + @BikeID + ' changed from ' + @CurStatus + ' to ' + @Status + '.'
RETURN 0
GO


/**  TEST  - uspAddMotorbike                                **/
/**  Runs in a transaction and is rolled back at the end.        **/
BEGIN TRAN
DECLARE @Status INT, @ExistingPlate VARCHAR(8)
SELECT TOP 1 @ExistingPlate = bike_plate_number FROM Motorbike

EXEC @Status = uspAddMotorbike NULL, 'FBA1234A', 'Honda', 'Test', 150, 'C1', 'S01'
SELECT 'Test 1 (-601 missing info)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0008', 'FBA1234A', 'Honda', 'Test', 150, 'C1', 'S01'
SELECT 'Test 2 (-602 duplicate bike ID)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0050', @ExistingPlate, 'Honda', 'Test', 150, 'C1', 'S01'
SELECT 'Test 3 (-603 duplicate plate)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0050', 'FBA1234A', 'Honda', 'Test', 150, 'ZZ', 'S01'
SELECT 'Test 4 (-604 no category)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0050', 'FBA1234A', 'Honda', 'Test', 150, 'C1', 'ZZZ'
SELECT 'Test 5 (-605 no station)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0050', 'FBA1234A', 'Honda', 'Test', 0, 'C1', 'S01'
SELECT 'Test 6 (-606 invalid cc)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0050', 'FBA1234A', 'Honda', 'Test', 650, 'C1', 'S01'
SELECT 'Test 7 (-607 cc vs licence)' AS Test, @Status AS Status

EXEC @Status = uspAddMotorbike 'B0050', 'FBA1234A', 'Honda', 'Test', 150, 'C1', 'S01'
SELECT 'Test 8 (0 valid)' AS Test, @Status AS Status
SELECT * FROM Motorbike WHERE bike_id = 'B0050'

ROLLBACK
GO


/**  TEST - uspUpdateBikeStatus                            **/
/**  Runs in a transaction and is rolled back at the end.        **/
BEGIN TRAN
DECLARE @Status INT, @TestBike CHAR(5), @TestBike2 CHAR(5)

-- Pick two available bikes with no unreturned rentals
SELECT TOP 1 @TestBike = bike_id FROM Motorbike
WHERE bike_status = 'Available'
  AND bike_id NOT IN (SELECT rent_bikeid FROM BikeRental WHERE rent_total_cost = 0)
ORDER BY bike_id

SELECT TOP 1 @TestBike2 = bike_id FROM Motorbike
WHERE bike_status = 'Available' AND bike_id <> @TestBike
  AND bike_id NOT IN (SELECT rent_bikeid FROM BikeRental WHERE rent_total_cost = 0)
ORDER BY bike_id

EXEC @Status = uspUpdateBikeStatus NULL, 'Maintenance'
SELECT 'Test 1 (-701 missing info)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus 'B9999', 'Maintenance'
SELECT 'Test 2 (-702 bike does not exist)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Broken'
SELECT 'Test 3a (-703 invalid status)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Not Available'
SELECT 'Test 3b (-703 Not Available is trigger-only)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Available'
SELECT 'Test 4 (-704 same status)' AS Test, @Status AS Status

-- Give @TestBike a future booking (same placeholders as uspCreateReservation)
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date,
                        rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES (DATEADD(HOUR, 9, CAST(DATEADD(DAY, 7, CAST(GETDATE() AS DATE)) AS SMALLDATETIME)),
        2, '2079-06-06', 0, 0, 'M00002', @TestBike)

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Maintenance'
SELECT 'Test 5a (-705 booked bike -> Maintenance)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Available'
SELECT 'Test 5b (-705 booked bike -> Available, stops double booking)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike2, 'Maintenance'
SELECT 'Test 6 (0 valid: Available -> Maintenance)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike2, 'Retired'
SELECT 'Test 7 (0 valid: Maintenance -> Retired)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike2, 'Available'
SELECT 'Test 8 (-706 retired bike)' AS Test, @Status AS Status

SELECT bike_id, bike_status FROM Motorbike WHERE bike_id IN (@TestBike, @TestBike2)

ROLLBACK
Go
