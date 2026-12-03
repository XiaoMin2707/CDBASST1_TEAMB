-- Ng Sook Min Calista
-- S10268653F
-- task:handle the bikes available to rent
/*SELECT* FROM BikeCategory
SELECT* FROM Motorbike
SELECT* FROM BikeStation*/ 

DROP PROCEDURE IF EXISTS uspAddMotorbike;
GO

CREATE PROC uspAddMotorbike
    @BikeID CHAR(5), @PlateNumber VARCHAR(8), @Brand VARCHAR(15),
    @Model VARCHAR(20), @EngineCC DECIMAL(5,1),
    @CategoryID CHAR(2), @StationID CHAR(3)
AS
    IF @BikeID IS NULL OR @PlateNumber IS NULL OR @Brand IS NULL OR @Model IS NULL
       OR @EngineCC IS NULL OR @CategoryID IS NULL OR @StationID IS NULL
        RETURN -601 -- -601 => missing information

    IF EXISTS (SELECT * FROM Motorbike WHERE bike_id = @BikeID)
        RETURN -602 -- -602 => duplicate bike ID

    IF EXISTS (SELECT * FROM Motorbike WHERE bike_plate_number = @PlateNumber)
        RETURN -603 -- -603 => duplicate plate number

    IF NOT EXISTS (SELECT * FROM BikeCategory WHERE cat_id = @CategoryID)
        RETURN -604 -- -604 => category does not exist

    IF NOT EXISTS (SELECT * FROM BikeStation WHERE stat_id = @StationID)
        RETURN -605 -- -605 => station does not exist

    IF @EngineCC <= 0
        RETURN -606 -- -606 => invalid engine cc

    -- Optional: engine cc must match the category's licence class
    -- (2B up to 200cc, 2A 201-400cc, 2 above 400cc)
    DECLARE @CatLicence VARCHAR(2)
    SELECT @CatLicence = cat_licence_class FROM BikeCategory WHERE cat_id = @CategoryID
    IF (@CatLicence = '2B' AND @EngineCC > 200)
       OR (@CatLicence = '2A' AND (@EngineCC <= 200 OR @EngineCC > 400))
       OR (@CatLicence = '2' AND @EngineCC <= 400)
        RETURN -607 -- -607 => engine cc does not match category licence class

    INSERT INTO Motorbike (bike_id, bike_plate_number, bike_brand, bike_model,
                           bike_engine_cc, bike_status, bike_category, bike_station)
    VALUES (@BikeID, @PlateNumber, @Brand, @Model, @EngineCC,
            'Available', @CategoryID, @StationID)

    IF @@ERROR <> 0
        RETURN -608 -- -608 => insert error

RETURN 0 -- 0 => successful
GO

CREATE PROC uspUpdateBikeStatus
    @BikeID CHAR(5),
    @Status VARCHAR(15)
AS
    IF @BikeID IS NULL OR @Status IS NULL
        RETURN -701 -- -701 => missing information

    IF NOT EXISTS (SELECT * FROM Motorbike WHERE bike_id = @BikeID)
        RETURN -702 -- -702 => bike does not exist

    IF @Status NOT IN ('Available', 'Rented', 'Maintenance', 'Retired')
        RETURN -703 -- -703 => invalid status

    IF EXISTS (SELECT * FROM Motorbike WHERE bike_id = @BikeID AND bike_status = @Status)
        RETURN -704 -- -704 => status is already the same

    -- Cannot take a bike out of service while it has an unreturned rental
    -- (team convention: rent_total_cost = 0 means not yet returned)
    IF @Status IN ('Maintenance', 'Retired')
       AND EXISTS (SELECT * FROM BikeRental
                   WHERE rent_bikeid = @BikeID AND rent_total_cost = 0)
        RETURN -705 -- -705 => bike has an unreturned rental

    -- A retired bike is permanently out of service
    IF EXISTS (SELECT * FROM Motorbike WHERE bike_id = @BikeID AND bike_status = 'Retired')
        RETURN -706 -- -706 => retired bike cannot change status

    UPDATE Motorbike
    SET bike_status = @Status
    WHERE bike_id = @BikeID

    IF @@ERROR <> 0
        RETURN -707 -- -707 => update error

RETURN 0 -- 0 => successful
GO


/** TEST CALLS - uspAddMotorbike **/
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


/** TEST CALLS - uspUpdateBikeStatus **/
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
SELECT 'Test 3 (-703 invalid status)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Available'
SELECT 'Test 4 (-704 same status)' AS Test, @Status AS Status

-- Give @TestBike an unreturned rental (placeholders as per team convention)
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date,
                        rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('20261120 09:00', 2, '20261120 09:00', 0, 0, 'M00002', @TestBike)

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Maintenance'
SELECT 'Test 5 (-705 unreturned rental)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike, 'Rented'
SELECT 'Test 6 (0 valid: Available -> Rented)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike2, 'Retired'
SELECT 'Test 7 (0 valid: Available -> Retired)' AS Test, @Status AS Status

EXEC @Status = uspUpdateBikeStatus @TestBike2, 'Available'
SELECT 'Test 8 (-706 retired bike)' AS Test, @Status AS Status

SELECT bike_id, bike_status FROM Motorbike WHERE bike_id IN (@TestBike, @TestBike2)

ROLLBACK
<<<<<<< HEAD
GO
=======
GO
>>>>>>> 7a9c922c1cdd7e6014f9ea52ba34e8dfe1f62460
