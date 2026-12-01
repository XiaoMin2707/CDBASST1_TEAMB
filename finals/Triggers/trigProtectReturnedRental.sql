/* Purpose of Trigger 2: 
uspReturnMotorbike records a return and calculates its cost. 
This trigger keeps that record correct even ifsomeone changes BikeRental directly without the SP.
Areas linked: Returns (cost formula) + Fleet (categoryrates) + Reservations (booking details).  */

USE MBikeRental
GO

CREATE OR ALTER TRIGGER trigProtectReturnedRental
ON BikeRental
AFTER UPDATE, DELETE
AS

/** Rule 1: A returned rental cannot be deleted **/
-- inserted is empty, so this is a DELETE
IF NOT EXISTS (SELECT rent_id FROM inserted)
BEGIN
    IF EXISTS (SELECT rent_id FROM deleted WHERE rent_total_cost <> 0)
    BEGIN
        PRINT 'Error: A returned rental cannot be deleted. It is the record of what the member was charged.'
        ROLLBACK TRANSACTION
        RETURN
    END

    /** Rule 5 (cancel): a deleted booking frees its bike again **/
    UPDATE Motorbike
    SET bike_status = 'Available'
    WHERE bike_id IN (SELECT rent_bikeid FROM deleted WHERE rent_total_cost = 0)

    RETURN   -- deleting bookings that are not returned yet is allowed
END

/** Rule 2: A returned rental's booking details cannot be changed **/
IF EXISTS (SELECT i.rent_id
           FROM inserted i
           INNER JOIN deleted d ON i.rent_id = d.rent_id
           WHERE d.rent_total_cost <> 0
             AND (i.rent_start_date <> d.rent_start_date
               OR i.rent_duration   <> d.rent_duration
               OR i.rent_memberid   <> d.rent_memberid
               OR i.rent_bikeid     <> d.rent_bikeid))
BEGIN
    PRINT 'Error: The start date, duration, member and bike of a returned rental cannot be changed.'
    ROLLBACK TRANSACTION
    RETURN
END

/** Rule 3: Any rental with a cost must have a valid return date/time **/
-- (i.rent_total_cost <> 0 OR d.rent_total_cost <> 0) = returned, or being marked as returned
IF EXISTS (SELECT i.rent_id
           FROM inserted i
           INNER JOIN deleted d ON i.rent_id = d.rent_id
           WHERE (i.rent_total_cost <> 0 OR d.rent_total_cost <> 0)
             AND (i.rent_return_date <= i.rent_start_date
               OR i.rent_return_date > GETDATE()))
BEGIN
    PRINT 'Error: A returned rental must have a return date/time after its start and not in the future.'
    ROLLBACK TRANSACTION
    RETURN
END

/** Rule 4: Recalculate the total cost of every returned rental **/
-- Step 4a: days x daily rate + extra km x distance rate
UPDATE r
SET rent_total_cost = (i.rent_duration * c.cat_rental_rate)
                    + (i.rent_extra_km * c.cat_distance_rate)
FROM BikeRental r
INNER JOIN inserted i ON r.rent_id = i.rent_id
INNER JOIN deleted d ON d.rent_id = i.rent_id
INNER JOIN Motorbike m ON m.bike_id = i.rent_bikeid
INNER JOIN BikeCategory c ON c.cat_id = m.bike_category
WHERE i.rent_total_cost <> 0 OR d.rent_total_cost <> 0

-- Step 4b: add hours late x late penalty rate, only if returned after 7pm on the due date
-- Due date = 7pm on (start date + duration - 1); part-hours charged, rounded to 2 dp like the SP
UPDATE r
SET rent_total_cost = r.rent_total_cost
    + CAST(DATEDIFF(MINUTE,
                    DATEADD(HOUR, 19, DATEADD(DAY, i.rent_duration - 1,
                            CAST(CAST(i.rent_start_date AS DATE) AS SMALLDATETIME))),
                    i.rent_return_date) / 60.0 AS DECIMAL(8,2))
      * c.cat_late_penalty_rate
FROM BikeRental r
INNER JOIN inserted i ON r.rent_id = i.rent_id
INNER JOIN deleted d ON d.rent_id = i.rent_id
INNER JOIN Motorbike m ON m.bike_id = i.rent_bikeid
INNER JOIN BikeCategory c ON c.cat_id = m.bike_category
WHERE (i.rent_total_cost <> 0 OR d.rent_total_cost <> 0)
  AND i.rent_return_date > DATEADD(HOUR, 19, DATEADD(DAY, i.rent_duration - 1,
                               CAST(CAST(i.rent_start_date AS DATE) AS SMALLDATETIME)))

/** Rule 5 (return): a rental that has just been returned frees its bike **/
-- Just returned = cost was 0 before (deleted) and is not 0 now (inserted)
UPDATE m
SET bike_status = 'Available'
FROM Motorbike m
INNER JOIN inserted i ON m.bike_id = i.rent_bikeid
INNER JOIN deleted d ON d.rent_id = i.rent_id
WHERE d.rent_total_cost = 0 AND i.rent_total_cost <> 0
GO
/* Test*/
PRINT '--- Before: rental 1 ---'
SELECT rent_id, rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost
FROM BikeRental WHERE rent_id = 1
GO

PRINT '--- Test 1 (BLOCKED, rule 1): delete returned rental 1 ---'
DELETE FROM BikeRental WHERE rent_id = 1
GO

PRINT '--- Test 2 (BLOCKED, rule 2): change duration of returned rental 1 ---'
UPDATE BikeRental SET rent_duration = 3 WHERE rent_id = 1
GO

PRINT '--- Test 3 (BLOCKED, rule 3): return date before the start ---'
UPDATE BikeRental SET rent_return_date = '2026/09/30 5:00 PM' WHERE rent_id = 1
GO

PRINT '--- Test 4 (BLOCKED, rule 3): mark a booking as returned without a return date ---'
-- Booking with placeholders (return date '2079-06-06', cost 0), same as uspCreateReservation
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date,
                        rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026/11/20 9:00 AM', 1, '2079-06-06', 0, 0, 'M00002', 'B0002')
-- Setting a cost directly, skipping uspReturnMotorbike
UPDATE BikeRental SET rent_total_cost = 999
WHERE rent_memberid = 'M00002' AND rent_bikeid = 'B0002' AND rent_total_cost = 0
GO

PRINT '--- Test 5 (ALLOWED, rule 4): edit the cost of rental 1 to $1 directly ---'
PRINT '    Expected: trigger replaces it with the correct $53.60'
UPDATE BikeRental SET rent_total_cost = 1 WHERE rent_id = 1
SELECT rent_id, rent_extra_km, rent_total_cost FROM BikeRental WHERE rent_id = 1
GO

PRINT '--- Test 6 (ALLOWED, rule 4): correct rental 1 extra km from 18 to 28 ---'
PRINT '    Expected: 1 x $50 + 28 x $0.20 = $55.60'
UPDATE BikeRental SET rent_extra_km = 28 WHERE rent_id = 1
SELECT rent_id, rent_extra_km, rent_total_cost FROM BikeRental WHERE rent_id = 1

-- Put the sample data back (expected $53.60 again)
UPDATE BikeRental SET rent_extra_km = 18 WHERE rent_id = 1
SELECT rent_id, rent_extra_km, rent_total_cost FROM BikeRental WHERE rent_id = 1
GO

PRINT '--- Test 7 (ALLOWED, rule 4): late correction - return time changed to 9:30pm ---'
PRINT '    Expected: $53.60 + 2.5 hrs x $5 = $66.10, then back to $53.60'
UPDATE BikeRental SET rent_return_date = '2026/10/01 9:30 PM' WHERE rent_id = 1
SELECT rent_id, rent_return_date, rent_total_cost FROM BikeRental WHERE rent_id = 1

UPDATE BikeRental SET rent_return_date = '2026/10/01 5:00 PM' WHERE rent_id = 1
SELECT rent_id, rent_return_date, rent_total_cost FROM BikeRental WHERE rent_id = 1
GO
PRINT '--- Test 8 (ALLOWED, rule 5): uspReturnMotorbike records a return and frees the bike ---'
PRINT '    Expected: status 0, 20 km on 1 day, on time -> $50.00, B0002 back to Available'
DECLARE @RentID INT, @Status INT, @ExtraKm INT, @HoursLate DECIMAL(8,2), @TotalCost SMALLMONEY

SELECT @RentID = MAX(rent_id) FROM BikeRental
WHERE rent_memberid = 'M00002' AND rent_bikeid = 'B0002' AND rent_total_cost = 0

EXEC @Status = uspReturnMotorbike @RentID, '2026/11/20 6:00 PM', 20,
     @ExtraKm OUTPUT, @HoursLate OUTPUT, @TotalCost OUTPUT
PRINT 'Status: ' + CAST(@Status AS VARCHAR(5))
SELECT rent_id, rent_return_date, rent_extra_km, rent_total_cost FROM BikeRental WHERE rent_id = @RentID
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = 'B0002'
GO

PRINT '--- Test 9 (ALLOWED, rules 1 and 5): cancel (delete) a booking not yet returned ---'
PRINT '    Expected: booking deleted, B0002 back to Available'
DECLARE @RentID INT
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date,
                        rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026/11/21 9:00 AM', 1, '2079-06-06', 0, 0, 'M00002', 'B0002')
SET @RentID = SCOPE_IDENTITY()

SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = 'B0002'   -- Not Available (set by Priscilla's booking trigger)

DELETE FROM BikeRental WHERE rent_id = @RentID

PRINT 'Booking ' + CAST(@RentID AS VARCHAR(10)) + ' deleted (allowed).'
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = 'B0002'   -- Available again
GO
