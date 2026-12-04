USE MBikeRental
GO

-- Trigger 1
/*  Student Name : Tan Yi Ru Priscilla                          */
/*  Student ID   : S10273832E                                   */
/*  Function     : Creating Reservation                         */
/*  Object       : trigSetBikeNotAvailableReservation           */
/*                 (AFTER INSERT on BikeRental)                 */
/*                                                              */
/*  Purpose:                                                    */
/*  Sets the bike of a new reservation to 'Not Available'.      */
/*  Rejects and rolls back an open rental if the bike is out    */
/*  of service or already booked on any of the same days.       */
/*  Applies to every insert, including ones that bypass         */
/*  uspCreateReservation.                                       */


DROP TRIGGER IF EXISTS trigSetBikeNotAvailableReservation
--DO NOT KEEP THIS IN FINAL SUBMISSION, THIS IS JUST TO DELETE THE OLD TRIGGERS WHICH HAVE BEEN REMOVED, RUNNING IT ONCE WILL SUFFICE
--DROP TRIGGER IF EXISTS trigPreventDoubleBooking   -- earlier version (replaced)
GO

CREATE TRIGGER trigSetBikeNotAvailableReservation
ON BikeRental
AFTER INSERT
AS
BEGIN
    /* Stops SQL Server from sending "rows affected" messages for the statements in this
       trigger, which could be mistaken for the result of the CreateReservation SP. */
    SET NOCOUNT ON;

    -- Rejects an open rental for a bike that is out of service:
    -- not 'Available' and no other open rental (outside this insert) to explain the status
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Motorbike m ON m.bike_id = i.rent_bikeid
        WHERE i.rent_total_cost = 0
          AND m.bike_status <> 'Available'
          AND NOT EXISTS (
              SELECT 1
              FROM BikeRental r
              WHERE r.rent_bikeid = m.bike_id
                AND r.rent_total_cost = 0
                AND r.rent_id NOT IN (SELECT rent_id FROM inserted)
          )
    )
    BEGIN
        RAISERROR('Bike is not available for reservation.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END

    -- Rejects an open rental when the bike already has another open rental on any of the same days
    -- (the other rental can be an older row or another row of the same insert).
    -- A rental occupies the calendar days from its start date for its duration. Two rentals cannot share a day
    -- (pickup is from 7:00am, return by 7:00pm), so a booked bike can still be booked for other days.
    -- An unreturned rental whose last day has passed (overdue) occupies the bike until it is returned,
    -- so the bike cannot be booked on any later day.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN BikeRental r ON r.rent_bikeid = i.rent_bikeid
                               AND r.rent_id <> i.rent_id
        WHERE i.rent_total_cost = 0
          AND r.rent_total_cost = 0
          AND CAST(r.rent_start_date AS DATE) <= DATEADD(DAY, i.rent_duration - 1, CAST(i.rent_start_date AS DATE))
          AND CASE WHEN DATEADD(DAY, r.rent_duration - 1, CAST(r.rent_start_date AS DATE)) < CAST(GETDATE() AS DATE)
                   THEN CAST('9999-12-31' AS DATE)   -- overdue and not returned: occupies the bike until it is returned
                   ELSE DATEADD(DAY, r.rent_duration - 1, CAST(r.rent_start_date AS DATE))
              END >= CAST(i.rent_start_date AS DATE)
    )
    BEGIN
        RAISERROR('The bike is already booked on some of the requested days.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END

    -- Booking accepted: the bike now shows as 'Not Available'
    UPDATE m
    SET    m.bike_status = 'Not Available'
    FROM   Motorbike m
    INNER JOIN inserted i ON m.bike_id = i.rent_bikeid
    WHERE  i.rent_total_cost = 0;

    IF @@ROWCOUNT > 0
        PRINT 'Booking accepted: the bike is now set to ''Not Available''.'
END
GO


-- Trigger 2
/*  Student Name : Tan Yi Ru Priscilla                          */
/*  Student ID   : S10273832E                                   */
/*  Function     : Cancelling Reservation                       */
/*  Object       : trigCancelReservation                        */
/*                 (AFTER DELETE on BikeRental)                 */
/*                                                              */
/*  Purpose:                                                    */
/*  Frees the bike when a reservation is deleted, but only      */
/*  if it has no other open rental left. Rejects and rolls      */
/*  back the deletion of a returned rental. Applies to every    */
/*  delete, including ones that bypass uspDeleteReservation.    */


DROP TRIGGER IF EXISTS trigCancelReservation
--DO NOT KEEP THIS IN FINAL SUBMISSION, THIS IS JUST TO DELETE THE OLD TRIGGERS WHICH HAVE BEEN REMOVED, RUNNING IT ONCE WILL SUFFICE
--DROP TRIGGER IF EXISTS trigProtectRentalHistory           -- old Trigger 3 (merged) 
--DROP TRIGGER IF EXISTS trigSetBikeAvailableCancellation   -- old Trigger 2 (merged)
GO

CREATE TRIGGER trigCancelReservation
ON BikeRental
AFTER DELETE
AS
BEGIN
    /* Stops SQL Server from sending "rows affected" messages for the statements in this
       trigger, which could be mistaken for the result of the DeleteReservation SP. */
    SET NOCOUNT ON;

    -- Check first: a returned rental (cost recorded) cannot be deleted,
    -- because it is the record of what the member was charged
    IF EXISTS (SELECT 1 FROM deleted WHERE rent_total_cost <> 0)
    BEGIN
        RAISERROR('A returned rental cannot be deleted. It is the record of what the member was charged.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END

    -- Then free the bike, unless it still has another open rental
    UPDATE m
    SET    m.bike_status = 'Available'
    FROM   Motorbike m
    WHERE  m.bike_id IN (SELECT rent_bikeid FROM deleted)
      AND  NOT EXISTS (
               SELECT 1
               FROM BikeRental r
               WHERE r.rent_bikeid = m.bike_id
                 AND r.rent_total_cost = 0
           );

    IF @@ROWCOUNT > 0
        PRINT 'Reservation cancelled: the bike is now set to ''Available''.'
    ELSE
        PRINT 'Reservation cancelled: the bike stays ''Not Available'' because it still has another open rental.'
END
GO


-- Trigger 3
/*  Student Name : Tan Yi Ru Priscilla                          */
/*  Student ID   : S10273832E                                   */
/*  Function     : Keeping bike status correct                  */
/*  Object       : trigKeepBikeStatusInSync                     */
/*                 (AFTER UPDATE on Motorbike)                  */
/*                                                              */
/*  Purpose:                                                    */
/*  Keeps bike_status in step with the bookings: a bike set     */
/*  to 'Available' while it still has an open rental is set     */
/*  back to 'Not Available'.                                    */

-- Why this trigger is needed: a bike can have several open bookings on different days. Example: bike B1 is booked
-- for 22 to 26 Dec and 10 Jan, so it shows 'Not Available'. When the 22 to 26 Dec rental is returned or cancelled,
-- Si Yu's trigger may set B1 to 'Available' without checking for other bookings, which is
-- wrong because the 10 Jan booking is still open. This trigger sets B1 back to 'Not Available'.
-- It corrects the status silently (no error), so the statement that caused it still succeeds.

DROP TRIGGER IF EXISTS trigKeepBikeStatusInSync
GO

CREATE TRIGGER trigKeepBikeStatusInSync
ON Motorbike
AFTER UPDATE
AS
BEGIN
    -- Stops SQL Server from sending "rows affected" messages from this trigger.
    SET NOCOUNT ON;

    -- Corrects the status silently (no error), so the statement that caused it still succeeds. This also fixes
    -- a status set by another trigger or a manual update that frees a bike which has a later booking.
    IF UPDATE(bike_status)
    BEGIN
        UPDATE m
        SET    m.bike_status = 'Not Available'
        FROM   Motorbike m
        INNER JOIN inserted i ON m.bike_id = i.bike_id
        WHERE  i.bike_status = 'Available'
          AND  EXISTS (
                   SELECT 1
                   FROM BikeRental r
                   WHERE r.rent_bikeid = m.bike_id
                     AND r.rent_total_cost = 0
               );

        IF @@ROWCOUNT > 0
            PRINT 'Bike status corrected: the bike stays ''Not Available'' because it still has an open rental.'
    END
END
GO


/* ================== TEST CALLS - Triggers ================== */
/* When a trigger rejects a statement it rolls back the whole batch, so each   */
/* rejection test ends with GO and then checks that nothing is left behind.    */

-- Trigger 1, rejection: a direct insert on days that overlap an existing booking (expect an error)
DECLARE @Status INT, @BikeID CHAR(5)
BEGIN TRAN
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5   -- books 22 to 26 Dec
SELECT @BikeID = rent_bikeid FROM BikeRental WHERE rent_id = (SELECT MAX(rent_id) FROM BikeRental)

INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-12-24 08:00', 2, '2079-06-06', 0, 0, 'M00002', @BikeID)   -- 24 to 25 Dec overlaps
GO
SELECT @@TRANCOUNT AS OpenTransactions   -- expect 0: the trigger rolled everything back
GO

-- Trigger 1, allowed: a booked bike can be booked again on other days (expect it to be saved)
DECLARE @Status INT, @BikeID CHAR(5)
BEGIN TRAN
EXEC @Status = uspCreateReservation 'M00002', 'C1', 'S06', '2026-12-22 07:00', 5   -- books 22 to 26 Dec
SELECT @BikeID = rent_bikeid FROM BikeRental WHERE rent_id = (SELECT MAX(rent_id) FROM BikeRental)

INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-12-27 08:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)   -- 27 Dec does not overlap

SELECT rent_id, rent_start_date, rent_duration, rent_bikeid
FROM   BikeRental
WHERE  rent_bikeid = @BikeID AND rent_total_cost = 0 AND rent_start_date >= '2026-12-01'

SELECT bike_id, bike_status
FROM   Motorbike
WHERE  bike_id = @BikeID   -- expect 'Not Available'
ROLLBACK TRAN
GO

-- Trigger 1, rejection: a bike that is out of service cannot be booked (expect an error)
DECLARE @BikeID CHAR(5)
BEGIN TRAN
SELECT TOP 1 @BikeID = bike_id FROM Motorbike WHERE bike_status = 'Available' ORDER BY bike_id
UPDATE Motorbike SET bike_status = 'Not Available' WHERE bike_id = @BikeID   -- no open rental explains it

INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-12-22 08:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)
GO
SELECT @@TRANCOUNT AS OpenTransactions   -- expect 0
GO

-- Trigger 1, rejection: a bike with an overdue unreturned rental cannot be booked (expect an error)
DECLARE @BikeID CHAR(5)
BEGIN TRAN
SELECT TOP 1 @BikeID = bike_id FROM Motorbike WHERE bike_status = 'Available' ORDER BY bike_id

-- an open rental whose last day (21 Nov) has passed and was never returned = overdue
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-11-21 09:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)

INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2027-03-01 09:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)   -- a later day, but the bike is still out
GO
SELECT @@TRANCOUNT AS OpenTransactions   -- expect 0
GO

-- Trigger 2, rejection: a returned rental cannot be deleted (expect an error)
DECLARE @BikeID CHAR(5), @ReturnedRentID INT
SELECT TOP 1 @BikeID = bike_id FROM Motorbike ORDER BY bike_id
BEGIN TRAN
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-11-01 09:00', 1, '2026-11-01 17:00', 0, 50, 'M00002', @BikeID)
SET @ReturnedRentID = SCOPE_IDENTITY()

DELETE FROM BikeRental WHERE rent_id = @ReturnedRentID
GO
SELECT @@TRANCOUNT AS OpenTransactions   -- expect 0
GO

-- Trigger 2, allowed: deleting a booking that is not returned frees the bike
-- The bike only becomes 'Available' when its LAST open rental is deleted.
DECLARE @BikeID CHAR(5), @RentA INT, @RentB INT
BEGIN TRAN
SELECT TOP 1 @BikeID = bike_id FROM Motorbike WHERE bike_status = 'Available' ORDER BY bike_id

INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-12-10 09:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)
SET @RentA = SCOPE_IDENTITY()
INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-12-22 09:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)
SET @RentB = SCOPE_IDENTITY()
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available' (Trigger 1)

DELETE FROM BikeRental WHERE rent_id = @RentA
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available': still has another open rental

DELETE FROM BikeRental WHERE rent_id = @RentB
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Available'
ROLLBACK TRAN
GO

-- Trigger 3: setting a bike to 'Available' while it still has an open rental is corrected
-- (this is what Si Yu's trigger does when one of two bookings is cancelled or returned)
DECLARE @BikeID CHAR(5)
BEGIN TRAN
SELECT TOP 1 @BikeID = bike_id FROM Motorbike WHERE bike_status = 'Available' ORDER BY bike_id

INSERT INTO BikeRental (rent_start_date, rent_duration, rent_return_date, rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES ('2026-12-22 09:00', 1, '2079-06-06', 0, 0, 'M00002', @BikeID)

UPDATE Motorbike SET bike_status = 'Available' WHERE bike_id = @BikeID
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Not Available': it still has an open rental

DELETE FROM BikeRental WHERE rent_bikeid = @BikeID AND rent_start_date = '2026-12-22 09:00'
UPDATE Motorbike SET bike_status = 'Not Available' WHERE bike_id = @BikeID
UPDATE Motorbike SET bike_status = 'Available' WHERE bike_id = @BikeID
SELECT bike_id, bike_status FROM Motorbike WHERE bike_id = @BikeID   -- expect 'Available': no open rental left
ROLLBACK TRAN
GO