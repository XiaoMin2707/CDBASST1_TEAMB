DECLARE @Status INT, @RentID INT, @BikeID CHAR(5)

BEGIN TRAN

/* ================== uspCreateReservation ================== */

-- Create Case 1: Successful booking (expect 0)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase1
-- Show the new reservation and the status of the assigned bike (expect 'Not Available')
SELECT TOP 1 * FROM BikeRental ORDER BY rent_id DESC
SELECT bike_id, bike_status FROM Motorbike
WHERE bike_id = (SELECT TOP 1 rent_bikeid FROM BikeRental ORDER BY rent_id DESC)


-- Create Case 2: Bike category does not exist (expect -406)
EXEC @Status = uspCreateReservation 'M00002', 'C9', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase2

-- Create Case 3: Member does not exist (expect -405)
EXEC @Status = uspCreateReservation 'M00010', 'C1', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase3

-- Create Case 4: Bike station does not exist (expect -407)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S99', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase4

-- Create Case 5: Member status is not active (expect -408)
EXEC @Status = uspCreateReservation 'M00001', 'C1', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase5

-- Create Case 6: Start date and time is in the past (expect -411)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S01', '2025-01-01 07:00', 5
SELECT @Status AS CreateCase6

-- Create Case 7: No available bike found (expect -412)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase7

-- Create Case 8: Bike category and licence class mismatch (expect -410)
EXEC @Status = uspCreateReservation 'M00005', 'C3', 'S04', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase8

-- Create Case 9: Bike category ID is NULL (expect -400)
EXEC @Status = uspCreateReservation 'M00002', NULL, 'S01', '2026-12-22 07:00', 5
SELECT @Status AS CreateCase9

-- Create Case 10: Pickup time is earlier than 7:00am (expect -404)
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 06:30', 5
SELECT @Status AS CreateCase10

/* ================== uspUpdateReservation ================== */

-- Get the reservation created in Create Case 1 for the update/delete tests
SELECT @RentID = MAX(rent_id) FROM BikeRental
SELECT @BikeID = rent_bikeid FROM BikeRental WHERE rent_id = @RentID

SELECT * FROM BikeRental WHERE rent_id = @RentID
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available'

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

-- Update Case 9: New start date in the past (expect -427)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', '2025-01-01 07:00', NULL
SELECT @Status AS UpdateCase9

-- Update Case 10: Duration of 0 days (expect -428)
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, 0
SELECT @Status AS UpdateCase10

-- Update Case 11: Rental already started (expect -426)
-- (simulate a rental that has started: move the start date to yesterday)
UPDATE BikeRental SET rent_start_date = DATEADD(DAY, -1, GETDATE()) WHERE rent_id = @RentID
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, 4
SELECT @Status AS UpdateCase11

-- Update Case 12: Bike already returned (expect -425)
-- (simulate a returned bike: set a return date in the past)
UPDATE BikeRental SET rent_return_date = DATEADD(HOUR, -1, GETDATE()) WHERE rent_id = @RentID
EXEC @Status = uspUpdateReservation @RentID, 'M00002', NULL, 4
SELECT @Status AS UpdateCase12


/* ================== uspDeleteReservation ================== */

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
-- (the reservation is still in the "returned" state from Update Case 12)
EXEC @Status = uspDeleteReservation @RentID, 'M00002'
SELECT @Status AS DeleteCase5

-- Delete Case 6: Rental already started (expect -445)
-- (reset to "not returned"; the start date is still yesterday from Update Case 11)
UPDATE BikeRental SET rent_return_date = '2079-06-06' WHERE rent_id = @RentID   -- back to "not returned"
EXEC @Status = uspDeleteReservation @RentID, 'M00002'
SELECT @Status AS DeleteCase6

-- Delete Case 7: Successful cancellation (expect 0)
-- (move the start date back to the future so the reservation can be cancelled)
UPDATE BikeRental SET rent_start_date = '2026-12-30 08:00' WHERE rent_id = @RentID   -- back to a future start
EXEC @Status = uspDeleteReservation @RentID, 'M00002'
SELECT @Status AS DeleteCase7
SELECT * FROM BikeRental WHERE rent_id = @RentID                      -- expect no rows
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID    -- expect 'Available' (delete trigger)

ROLLBACK TRAN


/* SELECT *
FROM BikeRental

SELECT * 
FROM Motorbike */