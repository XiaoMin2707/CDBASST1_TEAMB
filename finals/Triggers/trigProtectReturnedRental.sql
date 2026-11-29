/* Purpose of Trigger 2: 
uspReturnMotorbike records a return and calculates its cost. 
This trigger keeps that record correct even ifsomeone changes BikeRental directly without the SP.
Areas linked: Returns (cost formula) + Fleet (categoryrates) + Reservations (booking details).  */

USE MBikeRental
GO

CREATE OR ALTER PROC uspReturnMotorbike
(@rent_id INT,                         -- rental being returned
 @return_date SMALLDATETIME,           -- actual return date and time
 @km_driven INT,                       -- total km driven for the whole rental
 @extra_km INT OUTPUT,                 -- km charged above the free allowance
 @hours_late DECIMAL(8,2) OUTPUT,      -- hours after 7pm on the due date
 @total_cost SMALLMONEY OUTPUT)        -- final amount the member pays
AS
DECLARE @start_date SMALLDATETIME, @duration TINYINT, @recorded_cost SMALLMONEY,
        @bike_id CHAR(5), @cat_id CHAR(2),
        @rental_rate SMALLMONEY, @distance_rate SMALLMONEY, @penalty_rate SMALLMONEY,
        @free_km INT, @due_date SMALLDATETIME

-- Start the output parameters at 0 so the caller never receives NULL
SET @extra_km = 0
SET @hours_late = 0
SET @total_cost = 0

/** Check 1: Rental ID, return date and km driven must all be supplied **/
IF @rent_id IS NULL OR @return_date IS NULL OR @km_driven IS NULL
BEGIN
    PRINT 'Error: Rental ID, return date/time and km driven are all required.'
    RETURN -500
END

/** Check 2: The rental must exist                               **/
IF NOT EXISTS (SELECT rent_id FROM BikeRental WHERE rent_id = @rent_id)
BEGIN
    PRINT 'Error: Rental ID ' + CAST(@rent_id AS VARCHAR(10)) + ' does not exist.'
    RETURN -501
END

-- Get the rental details needed for the remaining checks and the cost
SELECT @start_date = rent_start_date, @duration = rent_duration,
       @recorded_cost = rent_total_cost, @bike_id = rent_bikeid
FROM BikeRental
WHERE rent_id = @rent_id

/** Check 3: The rental must not already be returned (cost 0 = not returned) **/
IF @recorded_cost <> 0
BEGIN
    PRINT 'Error: Rental ID ' + CAST(@rent_id AS VARCHAR(10))
        + ' has already been returned (total cost $'
        + CAST(@recorded_cost AS VARCHAR(12)) + ').'
    RETURN -502
END

/** Check 4: Return date/time must be after the start date/time  **/
IF @return_date <= @start_date
BEGIN
    PRINT 'Error: Return date/time (' + CAST(@return_date AS VARCHAR(20))
        + ') must be after the start date/time ('
        + CAST(@start_date AS VARCHAR(20)) + ').'
    RETURN -503
END

/** Check 5: Return date/time cannot be in the future            **/
IF @return_date > GETDATE()
BEGIN
    PRINT 'Error: Return date/time (' + CAST(@return_date AS VARCHAR(20))
        + ') cannot be in the future.'
    RETURN -504
END

/** Check 6: Km driven cannot be negative                        **/
IF @km_driven < 0
BEGIN
    PRINT 'Error: Km driven cannot be negative.'
    RETURN -505
END

-- Each booked day gets 20 free km; anything above that is extra km
SET @free_km = @duration * 20
SET @extra_km = @km_driven - @free_km
IF @extra_km < 0
    SET @extra_km = 0

/** Check 7: Extra km must fit in rent_extra_km (TINYINT, max 255) **/
IF @extra_km > 255
BEGIN
    PRINT 'Error: Extra km (' + CAST(@extra_km AS VARCHAR(10))
        + ') exceeds the maximum of 255. Free allowance is '
        + CAST(@free_km AS VARCHAR(10)) + ' km for '
        + CAST(@duration AS VARCHAR(3)) + ' day(s).'
    SET @extra_km = 0
    RETURN -506
END

-- Get the rates of the motorbike's category
SELECT @cat_id = c.cat_id, @rental_rate = c.cat_rental_rate,
       @distance_rate = c.cat_distance_rate, @penalty_rate = c.cat_late_penalty_rate
FROM Motorbike m
INNER JOIN BikeCategory c ON m.bike_category = c.cat_id
WHERE m.bike_id = @bike_id

/** Check 8: The motorbike must belong to a category so the rates can be found **/
IF @cat_id IS NULL
BEGIN
    PRINT 'Error: Motorbike ' + @bike_id + ' has no category, so its rates cannot be found.'
    SET @extra_km = 0
    RETURN -507
END

-- Due date = 7:00pm on the last booked day
SET @due_date = CAST(@start_date AS DATE)            -- midnight of the start day
SET @due_date = DATEADD(DAY, @duration - 1, @due_date) -- move to the last booked day
SET @due_date = DATEADD(HOUR, 19, @due_date)         -- 7:00pm on that day

-- Hours late: only counted if returned after the due time (part-hours included)
IF @return_date > @due_date
    SET @hours_late = DATEDIFF(MINUTE, @due_date, @return_date) / 60.0

-- Total cost = days x daily rate + extra km x distance rate + hours late x late penalty rate
SET @total_cost = (@duration * @rental_rate)
                + (@extra_km * @distance_rate)
                + (@hours_late * @penalty_rate)

-- Record the return
UPDATE BikeRental
SET rent_return_date = @return_date,
    rent_extra_km = @extra_km,
    rent_total_cost = @total_cost
WHERE rent_id = @rent_id

/** Check 9: The update must not cause an error                  **/
IF @@ERROR <> 0
BEGIN
    PRINT 'Error: Return for rental ID ' + CAST(@rent_id AS VARCHAR(10)) + ' could not be recorded.'
    SET @extra_km = 0
    SET @hours_late = 0
    SET @total_cost = 0
    RETURN -508
END

PRINT 'Rental ID ' + CAST(@rent_id AS VARCHAR(10)) + ' returned successfully.'

PRINT '  Due       : ' + CAST(@due_date AS VARCHAR(20))
PRINT '  Returned  : ' + CAST(@return_date AS VARCHAR(20))
PRINT '  Extra km  : ' + CAST(@extra_km AS VARCHAR(10))
PRINT '  Hours late: ' + CAST(@hours_late AS VARCHAR(10))
PRINT '  Total cost: $' + CAST(@total_cost AS VARCHAR(12))
RETURN 0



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